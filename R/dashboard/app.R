# app.R: the undercut dashboard. One Shiny app, three tabs (issues #79, #82, #85):
#
#   Pit Wall  replays the real 2025 pit battles lap by lap with the frozen final_v1;
#   What-if   moves the gap, the rival's response and the race situation;
#   Accuracy  shows the saved locked scores for 2025 and 2026.
#
# Run from the repository root:
#   Rscript -e "shiny::runApp('R/dashboard', launch.browser = TRUE)"
# or open this file in RStudio and press Run App.
#
# This file holds the app's data and logic: the What-if model, the Pit Wall data and the
# Accuracy files, the three tabs' layouts and their servers. R/dashboard/visuals.R holds
# every chart and card and the look. The model code itself comes from R/analysis.R.
# Until #85 this file was split over R/dashboard/app.R, R/dashboard/pitwall_tab.R,
# R/explorer/model.R and R/pitwall/pitwall_data.R; the code is the same.
#
# Start-up refits the What-if models on the 2018-2023 training races (about two seconds).
# Nothing here scores a held-out season: Pit Wall reads the CSV files that R/analysis.R
# wrote (step 12) and shows one battle's result only after Reveal, and Accuracy reads only
# the committed locked files. No JSON is read: every input is a CSV written by R.

suppressPackageStartupMessages({
  library(shiny)
  library(bslib)
  library(ggplot2)
  library(data.table)
})

# ------------------------------------------------------------------------------ the analysis code
# R/analysis.R is loaded into its own environment (sourcing it only defines functions)
# and its objects are copied here. Its functions keep their own definitions: the app's
# FEATURES, pct and scenario_rows below do not replace the analysis ones that share a name.
local({
  analysis <- new.env(parent = globalenv())
  sys.source(Find(file.exists, file.path(c(".", "..", "../.."), "R", "analysis.R")), envir = analysis)
  for (name in ls(analysis, all.names = TRUE)) assign(name, get(name, envir = analysis), envir = parent.env(environment()))
})

# ==============================================================================
# The What-if model (until #85 R/explorer/model.R)
# ==============================================================================
# Everything the What-if tab computes. It refits the same models as the analysis's
# training window (R/analysis.R, step 3b) on the same 2018-2023 training rows, with the
# same code, so with every input at its "plain pair" value it reproduces
# R/output/app/window_grid.csv. It never reads a 2024, 2025 or 2026 outcome: read_pairs()
# blanks them as it reads the file, and only training rows are fitted.

EXPLORER_MODELS <- c(final_v1 = "Final model (all inputs)",
                     primary_v1 = "Primary model (no pace or temperature)",
                     baseline_gap_v1 = "Gap only")
EXPLORER_OUTCOMES <- c(success_common_h3 = "Ahead from your stop lap + 4 through 3 more laps (common lap)",
                       success_h3 = "Ahead from the later out-lap through 3 more laps (primary)")

# The inputs a person can move, in the words the app shows. `step` is the slider step;
# `integer` inputs take whole numbers. Plain-pair values and slider ranges come from the data.
FEATURES <- data.table(
  column = c("tyre_age_diff", "recent_pace_diff_sec", "rejoin_traffic_cars",
             "circuit_pitlane_median_sec", "overtaking_difficulty", "track_temp_c"),
  label = c("Tyre age difference (laps)", "Recent pace difference (s per lap)",
            "Cars you would rejoin into",
            "Pit-lane time at the circuit (s)", "Passes per car-lap at the circuit",
            "Track temperature (deg C)"),
  help = c("Your tyre age minus the rival's. Positive: your tyres are older.",
           "Your median lap time minus the rival's over the last three laps. Positive: you have been slower.",
           "Cars projected to be within 2 s ahead of where you rejoin after your stop (rival not counted).",
           "Median elapsed time between pit entry and exit, including the stop. This is not net time lost against staying on track.",
           "Green-flag position changes per car-lap at this circuit. Higher means passing is easier.",
           "Track temperature on the lap before you stop."),
  step = c(1, 0.05, 1, 0.1, 0.001, 1),
  integer = c(TRUE, FALSE, TRUE, FALSE, FALSE, FALSE),
  # Train-only checks (analysis/sensitivity/model_checks.py, issue #76): the rival's
  # delay, recent pace and the gap hold up; the other five are not confirmed (95%
  # intervals cross zero).
  evidence = c("weak", "supported", "weak", "weak", "weak", "weak"),
  # Highest value a slider offers (none capped now).
  cap = c(NA, NA, NA, NA, NA, NA)
)

# Cars between is not a control (D-023). final_v1 still uses it, and the app holds it at
# the plain pair's value, no car between, which is how the report draws the window. Its
# straight-line term ran away at small gaps (93% with nine cars at 1 s), and in the
# training data it shows as a step at two cars, mostly at gaps of 4 to 6 s.
HIDDEN_AT_PLAIN <- "cars_between_at_ref"

#' Label shown next to an input whose effect the training data do not confirm.
WEAK_TAG <- "weak evidence"

#' Training rows with a known outcome (2018-2023 core pairs). Held-out outcomes are
#' already blank, and these rows are all from the training split anyway.
explorer_rows <- function(pairs, outcome) {
  core <- training_core(pairs)
  core[!is.na(core[[outcome]])]
}

#' Fit every model for every outcome once, at start-up (about two seconds), and keep
#' what the app needs: the fit, the plain-pair profile, the supported gaps per delay
#' group, slider ranges, and the observed training pairs for the "how often" line.
build_explorer <- function(pairs = read_pairs()) {
  fits <- list()
  for (oc in names(EXPLORER_OUTCOMES)) {
    rows <- explorer_rows(pairs, oc)
    plain <- grid_profile(rows, 1, "d1")
    ranges <- FEATURES[, {
      v <- as.numeric(rows[[column]]); v <- v[!is.na(v)]
      # Counts of cars run over everything seen; the rest over the middle 98%, so a
      # handful of extreme pairs (tyre gaps of 25 laps) do not stretch the slider.
      whole <- column %in% "rejoin_traffic_cars"
      lo <- if (whole) min(v) else quantile(v, 0.01, names = FALSE)
      hi <- if (whole) max(v) else quantile(v, 0.99, names = FALSE)
      if (!is.na(cap)) hi <- min(hi, cap)
      .(min = floor(lo / step) * step, max = ceiling(hi / step) * step,
        p05 = quantile(v, 0.05, names = FALSE), p10 = quantile(v, 0.10, names = FALSE),
        p90 = quantile(v, 0.90, names = FALSE), p95 = quantile(v, 0.95, names = FALSE),
        plain = plain[[column]])
    }, by = column]
    support <- rows[, .(lo = min(gap_before_sec), hi = max(gap_before_sec)), by = delay_group]
    models <- lapply(setNames(names(EXPLORER_MODELS), names(EXPLORER_MODELS)),
                     function(id) fit_model(SPECS[[id]], rows, oc))
    fits[[oc]] <- list(
      models = models,
      plain = plain, ranges = ranges, support = support,
      neighbours = lapply(models, function(m) neighbour_reference(rows, m$spec$numeric)),
      observed = training_core(pairs)[, c("gap_before_sec", "delay_group", "event_id", oc), with = FALSE],
      n_pairs = nrow(rows), n_races = uniqueN(rows$event_id))
  }
  fits
}

#' What "never seen" means for a model's inputs: the training pairs on the gap and the
#' model's features, each scaled by its training SD, and the distance from each pair to
#' its nearest other pair. A setting further from every training pair than 99% of
#' pairs are from their nearest neighbour is a combination the data never covered, even
#' when each slider on its own is in range.
neighbour_reference <- function(rows, features) {
  cols <- c("gap_before_sec", features)
  M <- sapply(cols, function(col) { v <- as.numeric(rows[[col]]); v[is.na(v)] <- median(v, na.rm = TRUE); v })
  centre <- colMeans(M); scale <- apply(M, 2, sd); scale[!is.finite(scale) | scale == 0] <- 1
  Z <- sweep(sweep(M, 2, centre), 2, scale, "/")
  D <- as.matrix(dist(Z)); diag(D) <- Inf
  list(cols = cols, centre = centre, scale = scale, Z = Z, limit = unname(quantile(apply(D, 1, min), 0.99)))
}

#' Distance from a setting to the nearest training pair, in the units above, and the
#' limit it is compared with.
nearest_pair <- function(ex, outcome, model_id, gap, values = list()) {
  ref <- ex[[outcome]]$neighbours[[model_id]]
  x <- vapply(ref$cols, function(col) {
    if (col == "gap_before_sec") return(gap)
    as.numeric(if (is.null(values[[col]])) ex[[outcome]]$plain[[col]] else values[[col]])
  }, numeric(1))
  z <- (x - ref$centre) / ref$scale
  list(distance = sqrt(min(colSums((t(ref$Z) - z)^2))), limit = ref$limit)
}

#' A scenario row: the plain pair with the given gap, delay group and feature values.
scenario_rows <- function(ex, outcome, gaps, group, values = list()) {
  prof <- copy(ex[[outcome]]$plain)[rep(1, length(gaps))]
  prof[, `:=`(gap_before_sec = gaps, delay_group = group)]
  for (col in names(values)) prof[[col]] <- as.numeric(values[[col]])
  prof
}

#' Chance of success for a new race (the race intercept integrated out), with an
#' approximate 95% range from the fit's standard errors (delta method on the linear
#' predictor; the race SD is held at its estimate).
predict_with_range <- function(m, rows) {
  X <- design_matrix(m$design, rows)
  eta <- drop(X %*% m$beta)
  k <- length(m$beta)
  se <- if (is.null(m$cov)) rep(NA_real_, length(eta)) else
    sqrt(pmax(rowSums((X %*% m$cov[1:k, 1:k, drop = FALSE]) * X), 0))
  integrate <- function(e) if (m$sigma <= 0) plogis(e) else drop(plogis(outer(e, m$sigma * GH$z, "+")) %*% GH$w)
  data.table(p = integrate(eta), lo = integrate(eta - 1.96 * se), hi = integrate(eta + 1.96 * se))
}

#' The response the person picks (1, 2 or 3 laps later) as the model's delay group.
delay_group_of <- function(laps) if (as.integer(laps) == 1) "d1" else "d23"

#' Gaps the model was fitted on for a delay group, on the report's 0.1 s grid.
supported_gaps <- function(ex, outcome, group) {
  s <- ex[[outcome]]$support[delay_group == group]
  GAPS[GAPS >= s$lo & GAPS <= s$hi]
}

#' The curve over the supported gaps for one delay group, and its 50% and 25% points
#' (same interpolation as the report's window).
scenario_curve <- function(ex, outcome, model_id, group, values = list()) {
  gaps <- supported_gaps(ex, outcome, group)
  m <- ex[[outcome]]$models[[model_id]]
  out <- cbind(data.table(gap_sec = gaps, delay_group = group),
               predict_with_range(m, scenario_rows(ex, outcome, gaps, group, values)))
  statuses <- lapply(c(p50 = 0.50, p25 = 0.25), function(t) crossing_status(gaps, out$p, t))
  attr(out, "crossings") <- vapply(statuses, function(s) s$x, numeric(1))
  attr(out, "crossing_status") <- vapply(statuses, function(s) s$status, character(1))
  out
}

#' One point: the chance at a single gap.
scenario_point <- function(ex, outcome, model_id, gap, group, values = list()) {
  predict_with_range(ex[[outcome]]$models[[model_id]], scenario_rows(ex, outcome, gap, group, values))
}

#' What moves the chance: each input in turn set to its 10th and 90th training
#' percentile, everything else as the person has it.
feature_swings <- function(ex, outcome, model_id, gap, group, values) {
  used <- ex[[outcome]]$models[[model_id]]$spec$numeric
  r <- ex[[outcome]]$ranges[column %in% used]
  if (!nrow(r)) return(data.table())
  rbindlist(lapply(seq_len(nrow(r)), function(i) {
    col <- r$column[i]
    at <- function(v) { vv <- values; vv[[col]] <- v; scenario_point(ex, outcome, model_id, gap, group, vv)$p }
    data.table(column = col, label = FEATURES[column == col, label],
               low_value = r$p10[i], high_value = r$p90[i],
               p_low = at(r$p10[i]), p_high = at(r$p90[i]),
               p_now = scenario_point(ex, outcome, model_id, gap, group, values)$p)
  }))
}

#' How often it happened in training: pairs with this delay group and a gap within
#' `width` seconds of the chosen one, and how many kept the place.
observed_near <- function(ex, outcome, gap, group, width = 0.5) {
  o <- ex[[outcome]]$observed
  near <- o[delay_group == group & abs(gap_before_sec - gap) <= width]
  known <- !is.na(near[[outcome]])
  list(n = sum(known), total = nrow(near), missing = sum(!known),
       races = uniqueN(near$event_id[known]), kept = sum(near[[outcome]][known] == 1),
       lo = gap - width, hi = gap + width)
}

# A threshold has a simple verbal interpretation only if the entire curve supports it.
crossing_description <- function(curve, key) {
  x <- attr(curve, "crossings")[[key]]
  if (is.finite(x)) return(sprintf("%.2f s", x))
  status <- attr(curve, "crossing_status")[[key]]
  threshold <- c(p50 = 0.5, p25 = 0.25)[[key]]
  if (identical(status, "flat_at_threshold")) return("flat at threshold")
  if (identical(status, "multiple_downward_crossings")) return("ambiguous: multiple crossings")
  if (all(curve$p < threshold)) return("below throughout support")
  if (all(curve$p > threshold)) return("above throughout support")
  "no unique downward crossing"
}

# This controls both plots and threshold tiles: delay comparisons require one clock.
comparison_groups <- function(outcome, selected_group) {
  if (outcome == "success_common_h3") c("d1", "d23") else selected_group
}

# ------------------------------------------------------------------------------ charts, cards and the look
source(file.path(ROOT, "R", "dashboard", "visuals.R"), local = TRUE)

# ==============================================================================
# What-if tab
# ==============================================================================
EX <- build_explorer()
DEFAULT_OUTCOME <- "success_common_h3"
RANGES <- EX[[DEFAULT_OUTCOME]]$ranges
# The report's bootstrap ranges for the plain pair (R/analysis.R, step 4), shown when the
# inputs match one of its grid points. Training races only.
BOOT_FILE <- file.path(ROOT, "R", "output", "app", "window_grid.csv")
BOOT <- if (file.exists(BOOT_FILE)) fread(BOOT_FILE) else data.table()
# The model pools a 2-lap and a 3-lap wait into one group, so the switch offers two choices.
RESPONSES <- c("Next lap" = 1, "2-3 laps later" = 2)
WEAK_INPUTS <- FEATURES[evidence == "weak", column]

#' Where a feature's slider starts: the plain-pair value on the slider's step.
slider_plain <- function(col, outcome = DEFAULT_OUTCOME) {
  step <- FEATURES[column == col, step]
  round(EX[[outcome]]$ranges[column == col]$plain / step) * step
}

feature_slider <- function(col) {
  f <- FEATURES[column == col]; r <- RANGES[column == col]
  nice_slider(col, r$min, r$max, slider_plain(col), f$step, weak = f$evidence == "weak", help = f$help)
}

whatif_ui <- nav_panel("What-if", value = "whatif",
  layout_columns(col_widths = c(4, 8),
    card(class = "align-self-start", card_body(
      nice_slider("gap", 0.1, 6, 1, 0.05),
      div(class = "ctl", div(class = "ctl-head", span(class = "ctl-name", "Rival pits")), seg("response", RESPONSES, 1)),
      feature_slider("recent_pace_diff_sec"),
      tags$details(class = "more",
        tags$summary("More conditions"),
        p(class = "hint", "Weak evidence: past races don't confirm these. Read any change as a guess."),
        lapply(WEAK_INPUTS, feature_slider),
        actionButton("reset", "Reset to a typical pit cycle", class = "btn-reset")),
      tags$details(class = "more",
        tags$summary("Model"),
        selectInput("model", "Model", choices = setNames(names(EXPLORER_MODELS), EXPLORER_MODELS), width = "100%"),
        selectInput("outcome", "What counts as sticking", choices = setNames(names(EXPLORER_OUTCOMES), EXPLORER_OUTCOMES), width = "100%"))
    )),
    div(
      card(card_body(uiOutput("hero"))),
      card(card_body(uiOutput("curve_head"), plotOutput("curve", height = "340px"))),
      accordion(open = FALSE,
        accordion_panel("What moves it most from here?",
          p(class = "chart-sub", "Each input from its 10th to its 90th percentile in past races, the rest as set."),
          plotOutput("swings", height = "300px")),
        accordion_panel("About this model", uiOutput("about"))))
  ))

whatif_server <- function(input, output, session) {
  # A slider sits on its step, so its starting position is the plain-pair value rounded
  # (23.2 s for 23.192 s, say). At that position the exact plain-pair value is used, so
  # the starting screen gives the report's numbers.
  values <- reactive(setNames(lapply(FEATURES$column, function(col) {
    if (isTRUE(abs(input[[col]] - slider_plain(col, input$outcome)) < 1e-9))
      EX[[input$outcome]]$ranges[column == col]$plain else input[[col]]
  }), FEATURES$column))
  group <- reactive(delay_group_of(input$response))

  observeEvent(input$reset, {
    for (col in FEATURES$column) updateSliderInput(session, col, value = slider_plain(col, input$outcome))
  })
  observeEvent(input$outcome, {
    r <- EX[[input$outcome]]$ranges
    for (col in FEATURES$column)
      updateSliderInput(session, col, min = r[column == col]$min, max = r[column == col]$max, value = slider_plain(col, input$outcome))
  }, ignoreInit = TRUE)

  point <- reactive(scenario_point(EX, input$outcome, input$model, input$gap, group(), values()))
  curves <- reactive({
    gs <- comparison_groups(input$outcome, group())
    lapply(setNames(gs, gs), function(g) scenario_curve(EX, input$outcome, input$model, g, values()))
  })
  plain_curve <- reactive(scenario_curve(EX, input$outcome, input$model, group()))
  is_plain <- reactive(all(vapply(FEATURES$column, function(col)
    isTRUE(abs(input[[col]] - slider_plain(col, input$outcome)) < 1e-9), logical(1))))

  output$hero <- renderUI({
    pt <- point(); g <- group()
    s <- EX[[input$outcome]]$support[delay_group == g]
    obs <- observed_near(EX, input$outcome, input$gap, g)
    chips <- list()
    chip <- ui_chip
    if (input$gap < s$lo || input$gap > s$hi)
      chips <- c(chips, list(chip("warn", "Beyond past gaps", sprintf(
        "No training pair had a gap below %.2f s or above %.2f s with this response, so this is an extrapolation.", s$lo, s$hi))))
    used <- EX[[input$outcome]]$models[[input$model]]$spec$numeric
    outside <- FEATURES[column %in% used & vapply(column, function(col) {
      r <- EX[[input$outcome]]$ranges[column == col]; v <- values()[[col]]; v < r$p05 - 1e-9 || v > r$p95 + 1e-9 }, logical(1)), label]
    if (length(outside))
      chips <- c(chips, list(chip("warn", "Unusual setting", paste0("Outside 90% of training pairs: ", paste(outside, collapse = "; "), "."))))
    unsupported <- FALSE
    if (input$model == "baseline_gap_v1") {
      chips <- c(chips, list(chip("flat", "Gap only: conditions ignored", "The gap-only model ignores the race situation sliders.")))
    } else {
      nn <- nearest_pair(EX, input$outcome, input$model, input$gap, values())
      if (nn$distance > nn$limit) {
        unsupported <- TRUE
        chips <- c(chips, list(chip("bad", "Unlike any past pit cycle", paste(
          "This combination of settings is unlike any past pit cycle (further from the nearest one than 99% of real cycles are),",
          "even if each slider on its own is in range. The model is guessing here."))))
      }
    }
    boot <- if (nrow(BOOT) && is_plain() && abs(input$gap * 10 - round(input$gap * 10)) < 1e-9)
      BOOT[model_id == input$model & outcome == input$outcome & delay_group == g & abs(gap_sec - input$gap) < 1e-9]
    kpi <- ui_kpi
    second <- if (length(boot) && nrow(boot) == 1) {
      kpi("Report's range", paste(pct(boot$p_lo), "to", pct(boot$p_hi)), "1,000 resampled race sets",
          "The report's pointwise band: 1,000 refits on resampled sets of training races.")
    } else if (input$model != "baseline_gap_v1") {
      base <- scenario_point(EX, input$outcome, input$model, input$gap, g)$p
      d <- round(100 * (pt$p - base))
      kpi("vs a typical pit cycle", sprintf("%s%d pts", if (d > 0) "+" else "", d), "same gap and response")
    } else kpi("vs a typical pit cycle", "0 pts", "gap-only model")
    cv <- curves()[[g]]
    past <- if (obs$n) sprintf("%d of %d", obs$kept, obs$n) else "none"
    whatif_hero(input$gap, g, pt$p, unsupported, chips, list(
      kpi("Likely range", paste(pct(pt$lo), "to", pct(pt$hi)), "fit uncertainty",
          paste("Approx. 95% fit interval (race SD fixed): the race SD is held at its estimate and its estimation uncertainty is omitted.",
                "Not a prediction interval or a simultaneous band.")),
      second,
      kpi("Past races near this gap", past, "kept the place",
          sprintf("Gap %.1f to %.1f s, same response, 2018-2023: %d complete pairs%s; %d missing of %d total; %d races.",
                  max(obs$lo, 0), obs$hi, obs$n, if (obs$n) sprintf(" (%s kept the place)", pct(obs$kept / obs$n)) else "",
                  obs$missing, obs$total, obs$races)),
      kpi("Falls below 50% at", crossing_description(cv, "p50"), sprintf("below 25%% at %s", crossing_description(cv, "p25")))))
  })

  output$curve_head <- renderUI({
    cs <- curves()
    whatif_curve_head(crossing_description(cs[[group()]], "p50"), length(cs))
  })

  output$curve <- renderPlot({
    plain <- if (!is_plain() && input$model != "baseline_gap_v1") plain_curve()
    whatif_curve_plot(curves(), group(), point(), input$gap, plain)
  }, res = 96)

  output$swings <- renderPlot({
    sw <- feature_swings(EX, input$outcome, input$model, input$gap, group(), values())
    if (nrow(sw)) {
      sw[, label := SLIDER_STYLE$label[match(column, SLIDER_STYLE$column)]]
      sw[, label := ifelse(FEATURES[match(column, FEATURES$column), evidence] == "weak", paste0(label, " (weak)"), label)]
    }
    whatif_swings_plot(sw, group())
  }, res = 96)

  output$about <- renderUI(whatif_about(EX[[input$outcome]]$n_pairs, EX[[input$outcome]]$n_races))
  invisible(environment())   # the reactives, for the tests
}

# ==============================================================================
# Accuracy tab
# ==============================================================================
# Reads only the committed locked results. Nothing is scored or fitted here.
ACC_OUTCOMES <- c("Primary" = "success_h3", "Common lap" = "success_common_h3")

accuracy_paths <- function(root = ROOT) {
  locked <- function(split, file) file.path(root, "evaluation", "locked_results", split, file)
  list(scores = file.path(root, "R", "output", "locked", "heldout_scores.csv"),
       calibration = c(test = locked("test", "calibration.csv"), transfer = locked("transfer", "calibration.csv")),
       intervals = c(test = locked("test", "metric_intervals.csv"), transfer = locked("transfer", "metric_intervals.csv")),
       coverage = file.path(root, "R", "output", "coverage", "core_scope_races_by_split.csv"),
       training = file.path(root, "R", "output", "models", "fit_summary.csv"),
       tuning = file.path(root, "R", "output", "tuning", "tune_metrics.csv"),
       cv = file.path(root, "R", "output", "sensitivity", "season_cv.csv"),
       cv_seasons = file.path(root, "R", "output", "sensitivity", "season_cv_by_season.csv"))
}

accuracy_load <- function(root = ROOT) {
  p <- accuracy_paths(root)
  read <- function(f) if (file.exists(f)) fread(f) else data.table()
  by_split <- function(files) rbindlist(lapply(names(files), function(s) { x <- read(files[[s]]); if (nrow(x)) x[, split := s]; x }), fill = TRUE)
  list(scores = read(p$scores), calibration = by_split(p$calibration), intervals = by_split(p$intervals),
       coverage = read(p$coverage), training = read(p$training), tuning = read(p$tuning),
       cv = read(p$cv), cv_seasons = read(p$cv_seasons))
}

ACC <- accuracy_load()

#' The final model against the gap-only baseline on one season and outcome, from the saved
#' scores. NULL unless both were scored on the same pairs.
accuracy_compare <- function(acc, oc, sp) {
  s <- acc$scores[outcome == oc & split == sp]
  f <- s[model_id == "final_v1"]; b <- s[model_id == "baseline_gap_v1"]
  if (nrow(f) != 1 || nrow(b) != 1 || f$scored_pairs != b$scored_pairs) return(NULL)
  ci <- acc$intervals[model_id == "final_v1" & outcome == oc & split == sp & metric == "log_loss_minus_baseline"]
  list(final = f, base = b, ll_diff = f$log_loss - b$log_loss,
       ll_lo = if (nrow(ci)) ci$p_lo else NA_real_, ll_hi = if (nrow(ci)) ci$p_hi else NA_real_)
}

accuracy_ui <- nav_panel("Accuracy", value = "accuracy",
  div(style = "display:flex; justify-content:space-between; align-items:flex-end; gap:16px; flex-wrap:wrap",
      div(h2(class = "title", "Tested on races it never saw"),
          p(class = "subtitle", "Frozen before 2025, then scored once. Saved results only.")),
      seg("acc_outcome", ACC_OUTCOMES, "success_h3", inline = TRUE)),
  uiOutput("acc_timeline"),
  layout_columns(col_widths = c(6, 6), uiOutput("acc_test"), uiOutput("acc_transfer")),
  layout_columns(col_widths = c(7, 5),
    card(card_body(
      div(style = "display:flex; justify-content:space-between; align-items:flex-start; gap:10px",
          div(h3(class = "chart-title", "Predicted vs. happened"),
              p(class = "chart-sub", "Pairs grouped by predicted chance. Dot size: number of pairs.")),
          seg("acc_season", setNames(names(ACC_SEASONS), ACC_SEASONS), "test", inline = TRUE)),
      plotOutput("acc_calibration", height = "400px"))),
    card(card_body(uiOutput("acc_compare")))),
  accordion(open = FALSE,
    accordion_panel("Calibration groups", tableOutput("acc_bins")),
    accordion_panel("Check on the training seasons, 2018 to 2023", uiOutput("acc_cv_note"), tableOutput("acc_cv")),
    accordion_panel("Limits", tags$ul(
      tags$li("Pairs whose follow-up was interrupted or missing are left out, not counted as failures."),
      tags$li("High-chance groups hold few pairs, and pairs in one race share its conditions."),
      tags$li("Four 2026 Sepang pairs use pit-lane data from the same race."),
      tags$li("Teams chose when to pit: these are associations, not the effect of pitting.")))))

accuracy_server <- function(input, output, session, acc = ACC) {
  oc <- reactive(if (length(input$acc_outcome)) input$acc_outcome else "success_h3")

  output$acc_timeline <- renderUI({
    tr <- acc$training[model_id == "final_v1" & outcome == oc()]
    tu <- if (oc() == "success_h3") acc$tuning[model_id == "baseline_gap_v1"] else data.table()   # every candidate was scored on the same pairs
    sc <- function(s) acc$scores[model_id == "final_v1" & outcome == oc() & split == s]
    accuracy_timeline(tr, tu, sc("test"), sc("transfer"))
  })

  season_tile <- function(sp) renderUI(accuracy_season_card(acc$scores[model_id == "final_v1" & outcome == oc() & split == sp], sp))
  output$acc_test <- season_tile("test")
  output$acc_transfer <- season_tile("transfer")

  season <- reactive(if (length(input$acc_season)) input$acc_season else "test")
  bins <- reactive(acc$calibration[model_id == "final_v1" & outcome == oc() & split == season() & n > 0])
  output$acc_calibration <- renderPlot({
    x <- bins()
    validate(need(nrow(x) > 0, "Saved calibration results unavailable."))
    accuracy_calibration_plot(x)
  }, res = 96, alt = "Predicted chance against how often the undercut happened, by group, with a dashed perfect-calibration line.")

  output$acc_compare <- renderUI(accuracy_compare_card(accuracy_compare(acc, oc(), season()), season()))

  output$acc_bins <- renderTable({
    x <- bins()
    validate(need(nrow(x) > 0, "Saved calibration results unavailable."))
    accuracy_bins_table(x)
  }, striped = FALSE, hover = TRUE)

  output$acc_cv_note <- renderUI(accuracy_cv_note(acc$cv[model_id == "final_v1" & outcome == oc()]))
  output$acc_cv <- renderTable({
    x <- acc$cv_seasons[outcome == oc()]
    validate(need(nrow(x) > 0, "Unavailable."))
    accuracy_cv_table(x)
  }, hover = TRUE)
}

# ==============================================================================
# Pit Wall tab (until #85 R/dashboard/pitwall_tab.R and R/pitwall/pitwall_data.R)
# ==============================================================================
# Replays the 130 core pit battles of 2025 lap by lap with the frozen final_v1. On every
# lap before the stop it gives the race engineer's call for "box at the end of this lap":
# box now (50% or more), marginal (25 to 50%) or stay out (under 25%). Reveal plays out
# the stops and shows what happened in that one battle.
#
# Data: the CSV files in R/pitwall/data/, written by R/analysis.R (step 12):
#   battles.csv       one row per 2025 core pit battle (130): who, laps, frozen chance
#   laps.csv          one row per battle and lap: gap, positions, tyres; on decision laps
#                     also the model's inputs and chances
#   meta.csv          one row: model, outcome, fitting pairs and races, share of one-lap responses
#   results_2025.csv  each battle's recorded result, read one battle at a time for the
#                     Reveal only (DECISIONS D-020); nothing here summarises it
#
# Held-out season (D-020): the battle list is ordered by race and lap, never by result.
# A battle's recorded result is read from results_2025.csv only after its Reveal, and only
# that battle's row. Nothing here computes a 2025 rate or score.

#' Battles, laps and meta. The recorded results are not read here (see pitwall_result()).
read_pitwall <- function(dir = PITWALL_DATA_DIR) {
  rd <- function(f, ...) fread(file.path(dir, f), na.strings = "NA", encoding = "UTF-8", ...)
  b <- rd("battles.csv", colClasses = list(character = c("battle_id", "event_id")))
  l <- rd("laps.csv", colClasses = list(character = c("battle_id", "status", "note", "cmp_c", "cmp_l")))
  # The battle list is ordered by race and decision lap, never by result.
  setorder(b, round, ref_lap)
  list(battles = b, laps = l, meta = rd("meta.csv"))
}

#' One battle's recorded result, for the Reveal. Reads only that battle's row (D-020).
pitwall_result <- function(id, dir = PITWALL_DATA_DIR) {
  r <- fread(file.path(dir, "results_2025.csv"), na.strings = "NA",
             colClasses = list(character = c("battle_id", "status")))
  r[battle_id == id]
}

# ---------------------------------------------------------------- how far to trust a lap's chance

#' Where the frozen model has data: its 2018-2024 core fitting pairs (features only, no
#' outcome is read). For each gap on a 0.1 s grid, the most cars between seen within
#' 0.5 s of it; for the continuous inputs, the 1st and 99th percentiles (issue #76).
support_table <- function(pairs = read_pairs()) {
  fit_rows <- pairs[in_core == 1 & year <= 2024]
  gaps <- round(seq(0, 6, by = 0.1), 1)
  cols <- c("tyre_age_diff", "recent_pace_diff_sec", "track_temp_c", "overtaking_difficulty", "circuit_pitlane_median_sec")
  list(
    source = "2018-2024 core pairs (the frozen model's fitting rows), features only",
    pairs = nrow(fit_rows),
    gap_grid = gaps,
    max_cars_near_gap = vapply(gaps, function(g) {
      v <- fit_rows[abs(gap_before_sec - g) <= 0.5, cars_between_at_ref]
      if (length(v)) as.integer(max(v)) else 0L
    }, 0L),
    range = lapply(setNames(cols, cols), function(col) {
      v <- as.numeric(fit_rows[[col]]); v <- v[!is.na(v)]
      unname(quantile(v, c(0.01, 0.99)))
    }))
}

TRUST_LABEL <- c(tyre_age_diff = "tyre-age difference", recent_pace_diff_sec = "recent pace", track_temp_c = "track temperature",
                 overtaking_difficulty = "circuit passing rate", circuit_pitlane_median_sec = "pit-lane time")

#' The note on a lap's chance: NULL, "rough" (3+ cars between, or an input outside the
#' 1st-99th percentile of the fitting pairs) or "none" (more cars between than any fitting
#' pair near this gap). One lap row of laps.csv.
trust_note <- function(row, support) {
  if (is.null(row) || !nrow(row) || is.na(row$p)) return(NULL)
  cars <- row$cars_between_at_ref
  i <- max(0, min(length(support$gap_grid) - 1, floor(row$gap * 10 + 0.5))) + 1   # rounds halves up, as the page did
  most <- support$max_cars_near_gap[i]
  if (!is.na(cars) && cars > most)
    return(list(level = "none", short = "No data behind this", text = sprintf(
      "No 2018 to 2024 pit cycle this close had this many cars running between the two (%d; the most seen was %d), so this chance has no data behind it.", cars, most)))
  out <- names(TRUST_LABEL)[vapply(names(TRUST_LABEL), function(k) {
    v <- row[[k]]; !is.na(v) && (v < support$range[[k]][1] || v > support$range[[k]][2]) }, TRUE)]
  bits <- character()
  if (!is.na(cars) && cars >= 3)
    bits <- c(bits, sprintf("%d cars are running between the two, a bunched-up field the model reads poorly", cars))
  if (length(out))
    bits <- c(bits, sprintf("the %s %s outside 98%% of past pit cycles", paste(TRUST_LABEL[out], collapse = " and "),
                            if (length(out) > 1) "are" else "is"))
  if (!length(bits)) return(NULL)
  list(level = "rough", short = "Rough estimate", text = paste0("Read this chance as rough: ", paste(bits, collapse = "; "), "."))
}


PW <- read_pitwall()
PW_SUPPORT <- support_table()
PW_STEP_MS <- 900; PW_REVEAL_MS <- 1100
`%||%` <- function(a, b) if (is.null(a)) b else a

#' Battle picker label: decision lap, the two cars and the gap at the call.
pw_battle_label <- function(b) {
  g <- PW$laps[battle_id == b$battle_id & lap == b$ref_lap, gap]
  sprintf("Lap %d \u00b7 %s behind %s \u00b7 %.1f s", b$ref_lap, b$chaser_code, b$leader_code, g)
}
PW_RACES <- unique(PW$battles[, .(event_id, round, race)])[order(round)]
pw_battles_of <- function(ev) {
  b <- PW$battles[event_id == ev]
  setNames(b$battle_id, vapply(seq_len(nrow(b)), function(i) pw_battle_label(b[i]), ""))
}

pitwall_ui <- nav_panel("Pit Wall", value = "pitwall", class = "pitwall-pane",
  tags$head(tags$style(HTML(PITWALL_STYLE)), tags$script(HTML(PITWALL_SCRIPT))),
  div(class = "pw",
    div(class = "pw-head",
      selectInput("pw_race", NULL, choices = setNames(PW_RACES$event_id, sub(" Grand Prix", " GP", PW_RACES$race)), selectize = FALSE),
      selectInput("pw_battle", NULL, choices = pw_battles_of(PW_RACES$event_id[1]), selectize = FALSE),
      pw_button("pw_shuffle", "Shuffle", "ghost", "Pick a random battle (S)"),
      tags$button(class = "pw-btn help ghost", title = "Keyboard shortcuts", `aria-label` = "Keyboard shortcuts",
                  onclick = "$('#pw-keys').toggleClass('show')", "?")),
    div(class = "pw-top",
      uiOutput("pw_call", class = "pcard pw-call-wrap", style = "padding:0"),
      div(class = "pcard pw-track",
        uiOutput("pw_phase", class = "pw-phase"),
        plotOutput("pw_strip", height = "150px"),
        uiOutput("pw_feats", class = "pw-feats"))),
    div(class = "pcard pw-chart",
      div(class = "pw-chart-head", uiOutput("pw_chart_title", inline = TRUE), uiOutput("pw_hover", inline = TRUE, class = "pw-hover"),
          seg("pw_mode", c("Chance" = "chance", "Gap" = "gap"), "chance", inline = TRUE)),
      plotOutput("pw_chart", height = "calc(100vh - 620px)", click = "pw_chart_click",
                 hover = hoverOpts("pw_chart_hover", delay = 60, delayType = "throttle"))),
    div(class = "pw-controls",
      pw_button("pw_prev", "&#9664;", title = "Previous lap (Left arrow)"),
      pw_button("pw_play", "&#9654; Play", title = "Play or pause (Space)"),
      pw_button("pw_next", "&#9654;", title = "Next lap (Right arrow)"),
      sliderInput("pw_lap", NULL, min = 1, max = 2, value = 1, step = 1, ticks = FALSE, width = "100%"),
      pw_button("pw_reveal", "Reveal", "primary", "Play out what happened (R)")),
    div(class = "pw-foot",
      span(HTML(sprintf("<b>final_v1</b>, frozen before 2025, fitted on %d pit battles, 2018 to 2024", PW$meta$fit_pairs))),
      span(HTML("Box now &ge; 50% &middot; marginal 25&ndash;50% &middot; stay out &lt; 25%")),
      span(title = paste("Locked 2025 test, primary outcome. The gap, the rival's response and recent pace hold up in past seasons;",
                         "inputs marked weak are not confirmed."),
           "Ran optimistic in 2025: about 23% predicted, 16.7% happened"))),
  div(class = "pw-keys", id = "pw-keys", HTML(paste(
    "<kbd>&larr;</kbd><kbd>&rarr;</kbd> step a lap<br><kbd>Space</kbd> play<br><kbd>R</kbd> reveal<br>",
    "<kbd>N</kbd> next battle<br><kbd>S</kbd> shuffle"))))

# ------------------------------------------------------------------------------ server
pitwall_server <- function(input, output, session) {
  start <- PW$battles$battle_id[1]
  bid <- reactiveVal(start); lap <- reactiveVal(NA_integer_); revealed <- reactiveVal(FALSE)
  playing <- reactiveVal(0)          # milliseconds between laps, 0 when paused
  started <- Sys.time()              # when play last started or stepped
  pushed <- integer()                # lap values sent to the slider, so their echo is not taken as a drag

  battle <- reactive(PW$battles[battle_id == bid()])
  laps <- reactive(PW$laps[battle_id == bid()])
  row_of <- function(k) laps()[lap == k]
  lap_min <- reactive(min(laps()$lap))
  lap_max <- reactive(if (revealed()) max(laps()$lap) else battle()$ref_lap)

  set_slider <- function(k = lap(), min = isolate(lap_min()), max = isolate(lap_max())) {
    # Only a change comes back as an input event, so only a change is remembered.
    if (!identical(as.integer(isolate(input$pw_lap)), as.integer(k))) pushed <<- c(pushed, k)
    updateSliderInput(session, "pw_lap", min = min, max = max, value = k)
  }
  set_lap <- function(k) { lap(k); set_slider(k) }
  stop_play <- function() { playing(0); updateActionButton(session, "pw_play", label = HTML("&#9654; Play")) }
  start_play <- function(ms) { started <<- Sys.time(); playing(ms); updateActionButton(session, "pw_play", label = HTML("&#10074;&#10074; Pause")) }

  choose <- function(id) {
    stop_play(); revealed(FALSE); bid(id)
    b <- PW$battles[battle_id == id]; first <- min(PW$laps[battle_id == id, lap])
    k <- b$ref_lap - min(6, b$ref_lap - first)     # start a few laps before the call
    lap(k)
    if (!identical(input$pw_race, b$event_id)) updateSelectInput(session, "pw_race", selected = b$event_id)
    updateSelectInput(session, "pw_battle", choices = pw_battles_of(b$event_id), selected = id)
    set_slider(k, first, b$ref_lap)
  }
  step <- function(d) {
    k <- lap() + d
    if (k < lap_min() || k > lap_max()) { stop_play(); return(FALSE) }
    set_lap(k); TRUE
  }
  reveal <- function() {
    if (revealed()) return()
    stop_play(); revealed(TRUE); b <- battle()
    lap(b$ref_lap); set_slider(b$ref_lap, lap_min(), max(laps()$lap))
    start_play(PW_REVEAL_MS)
  }
  play <- function() {
    if (playing() > 0) return(stop_play())
    if (lap() >= lap_max()) set_lap(lap_min())
    start_play(PW_STEP_MS)
  }

  # Start on the first battle, or on ?battle=<id>.
  observeEvent(TRUE, {
    want <- parseQueryString(session$clientData$url_search %||% "")$battle
    choose(if (length(want) && want %in% PW$battles$battle_id) want else start)
  }, once = TRUE)

  observeEvent(input$pw_race, {
    if (identical(battle()$event_id, input$pw_race)) return()
    choose(PW$battles[event_id == input$pw_race]$battle_id[1])
  }, ignoreInit = TRUE)
  observeEvent(input$pw_battle, if (!identical(input$pw_battle, bid()) && input$pw_battle %in% PW$battles$battle_id) choose(input$pw_battle),
               ignoreInit = TRUE)
  observeEvent(input$pw_lap, {
    k <- as.integer(input$pw_lap)
    hit <- match(k, pushed)
    if (!is.na(hit)) { pushed <<- pushed[-seq_len(hit)]; return() }   # our own update coming back
    if (is.na(lap()) || k == lap()) return()
    stop_play(); lap(k)
  }, ignoreInit = TRUE)
  observeEvent(input$pw_prev, { stop_play(); step(-1) })
  observeEvent(input$pw_next, { stop_play(); step(1) })
  observeEvent(input$pw_play, play())
  observeEvent(input$pw_reveal, reveal())
  observeEvent(input$pw_shuffle, choose(sample(PW$battles$battle_id, 1)))
  observeEvent(input$pw_key, {
    switch(input$pw_key,
      arrowleft = { stop_play(); step(-1) }, arrowright = { stop_play(); step(1) }, " " = play(), r = reveal(),
      n = choose(PW$battles$battle_id[match(bid(), PW$battles$battle_id) %% nrow(PW$battles) + 1]),
      s = choose(sample(PW$battles$battle_id, 1)))
  })
  observeEvent(input$pw_chart_click, {
    k <- round(input$pw_chart_click$x)
    if (k >= lap_min() && k <= lap_max()) { stop_play(); set_lap(k) }
  })
  # One lap per tick while playing; the first step comes one interval after Play.
  observe({
    ms <- playing(); req(ms > 0)
    invalidateLater(ms)
    isolate(if (1000 * as.numeric(difftime(Sys.time(), started, units = "secs")) >= ms - 100) { started <<- Sys.time(); step(1) })
  })
  observeEvent(revealed(), session$sendCustomMessage("pw-disable", list(id = "pw_reveal", disabled = revealed())))

  # The lap whose call is shown: this lap before the stop, the decision lap after it.
  shown <- reactive({ req(!is.na(lap())); b <- battle(); row_of(if (lap() <= b$ref_lap) lap() else b$ref_lap) })

  output$pw_call <- renderUI({
    req(!is.na(lap())); b <- battle(); k <- lap(); last <- max(laps()$lap)
    s <- shown()
    pw_call_card(b, s, k, trust_note(s, PW_SUPPORT),
                 if (revealed() && k == last) pw_result_card(b, row_of(b$ref_lap), pitwall_result(b$battle_id)),
                 PW$meta$share_d1)
  })

  output$pw_phase <- renderUI({ req(!is.na(lap())); pw_phase(battle(), lap()) })
  output$pw_feats <- renderUI({ req(!is.na(lap())); pw_feature_tiles(shown()) })
  output$pw_strip <- renderPlot({ req(!is.na(lap())); pw_strip_plot(battle(), row_of(lap()), lap()) }, res = 96, bg = "transparent")
  output$pw_chart_title <- renderUI(pw_chart_title(input$pw_mode))
  chart_data <- reactive({ req(!is.na(lap())); pw_chart_data(battle(), laps(), lap(), revealed(), input$pw_mode %||% "chance") })
  output$pw_chart <- renderPlot(pw_chart_plot(chart_data(), battle(), lap()), res = 96, bg = "transparent")
  output$pw_hover <- renderUI({ h <- input$pw_chart_hover; d <- chart_data(); pw_hover_text(h, d) })
  invisible(environment())   # the reactives, for the tests
}

# ==============================================================================
# The app
# ==============================================================================
ui <- page_navbar(
  title = span(span(class = "mark"), "Undercut"), id = "tab", theme = THEME, window_title = "Undercut", fillable = FALSE,
  header = tags$head(tags$style(HTML(STYLE)), tags$script(HTML(SCRIPT))),
  pitwall_ui, whatif_ui, accuracy_ui,
  nav_spacer(),
  nav_item(span(class = "fit-chip", title = paste(
    "final_v1 was chosen on 2024 and frozen before any 2025 race was scored (refitted on 2018 to 2024).",
    "What-if refits the same model on 2018 to 2023, the report's window."), "final_v1 · frozen before 2025")))

server <- function(input, output, session) {
  pw <- pitwall_server(input, output, session)
  wi <- whatif_server(input, output, session)
  accuracy_server(input, output, session)
}

shinyApp(ui, server)
