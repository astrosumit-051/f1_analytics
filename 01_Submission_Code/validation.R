# Display saved aggregates. The app does not score evaluation races or fit cross-validation folds.
VALIDATION_MODELS <- c(final_v1 = "Original model (final_v1)", baseline_gap_v1 = "Gap-only baseline (baseline_gap_v1)")
VALIDATION_OUTCOMES <- c(success_common_h3 = "Common-lap success", success_h3 = "Primary (own-lap) success")
VALIDATION_SEASONS <- c(test = "2025 held-out test", transfer = "2026 descriptive transfer")

validation_fingerprint <- function(root = ".") {
  # Normalize text line endings so a Windows checkout can read the same receipt.
  evidence <- setdiff(list.files(file.path(root, "data/validation"), "\\.csv$"), "verification.csv")
  paths <- c("app.R", "model.R", "model_core.R", "validation.R", "launch.R", "tools/check_submission.R",
             "www/Pit_Wall_Assistant.html", "data/pairs_train.csv", "data/chaser_position_at_ref.csv",
             "data/window_grid.csv", "data/run.json", file.path("data/validation", evidence))
  paths_on_disk <- file.path(root, paths)
  if (!all(file.exists(paths_on_disk))) return(NA_character_)
  contents <- lapply(paths_on_disk, readLines, warn = FALSE, encoding = "UTF-8")
  tmp <- tempfile()
  on.exit(unlink(tmp))
  writeBin(charToRaw(paste(unlist(Map(c, paths, contents), use.names = FALSE), collapse = "\n")), tmp)
  unname(tools::md5sum(tmp))
}

validation_load <- function(root = ".") {
  read <- function(name, columns) {
    path <- file.path(root, "data/validation", paste0(name, ".csv"))
    if (!file.exists(path)) return(data.frame())
    x <- tryCatch(utils::read.csv(path), error = function(e) NULL)
    if (all(columns %in% names(x))) x else data.frame()
  }
  by_season <- function(suffix, columns) do.call(rbind, lapply(names(VALIDATION_SEASONS), function(season) {
    x <- read(paste(season, suffix, sep = "_"), columns)
    if (nrow(x)) transform(x, split = season) else x
  }))
  model <- c("outcome", "model_id")
  rates <- c("mean_prediction", "observed_rate")
  bins <- by_season("calibration", c(model, rates, "bin", "n", "races"))
  cv <- c(model, "scored_matchups", "races", "log_loss", "brier")
  list(scores = read("heldout_scores", c(model, rates, "split", "scored_pairs", "scored_races",
                                        "missing_outcome", "missing_prediction_any_model", "eligible_pairs", "log_loss", "brier")),
       bins = bins[which(bins$n > 0), , drop = FALSE],
       intervals = by_season("metric_intervals", c(model, "metric", "estimate", "p_lo", "p_hi")),
       coverage = read("core_scope_races_by_split", c("split", "pairs")),
       training = read("fit_summary", c(model, "pairs")),
       tuning = read("tune_metrics", c("model_id", "scored_pairs")),
       cv = read("position_cv_pooled", cv), cv_seasons = read("position_cv_by_season", c(cv, "season")),
       receipt = read("verification", c("check", "status", "date", "fingerprint")),
       fingerprint = validation_fingerprint(root))
}

validation_rows <- function(x, oc, model = NULL, season = NULL) {
  if (!nrow(x)) return(x)
  x <- x[x$outcome == oc, , drop = FALSE]
  if (!is.null(model)) x <- x[x$model_id == model, , drop = FALSE]
  if (!is.null(season)) x <- x[x$split == season, , drop = FALSE]
  x
}

validation_pct <- function(x) sprintf("%.1f%%", 100 * x)
validation_num <- function(x) sprintf("%.4f", x)
validation_bin_label <- function(x) sprintf("%d\u2013%d%%", 20 * (x - 1L), 20 * x)

validation_comparison <- function(scored, intervals) {
  base <- scored[scored$model_id == "baseline_gap_v1", , drop = FALSE]
  original <- scored[scored$model_id == "final_v1", , drop = FALSE]
  counts <- c("eligible_pairs", "missing_outcome", "missing_prediction_any_model", "scored_pairs", "scored_races")
  if (nrow(base) != 1L || nrow(original) != 1L || anyNA(rbind(base[counts], original[counts])) ||
      !all(unlist(base[counts]) == unlist(original[counts])) ||
      abs(base$observed_rate - original$observed_rate) > 1e-12) return(NULL)
  metrics <- c("log_loss", "brier")
  b <- unlist(base[metrics], use.names = FALSE)
  f <- unlist(original[metrics], use.names = FALSE)
  delta <- f - b
  shown <- rep("Unavailable", length(metrics))
  crosses_zero <- FALSE
  if (nrow(intervals)) {
    intervals <- intervals[intervals$model_id == "final_v1", , drop = FALSE]
    limits <- intervals[match(paste0(metrics, "_minus_baseline"), intervals$metric), , drop = FALSE]
    valid <- which(is.finite(limits$p_lo) & is.finite(limits$p_hi) & abs(limits$estimate - delta) < 1e-10)
    shown[valid] <- sprintf("[%+.4f, %+.4f]", limits$p_lo[valid], limits$p_hi[valid])
    crosses_zero <- 1L %in% valid && limits$p_lo[1] <= 0 && limits$p_hi[1] >= 0
  }
  list(
    table = data.frame(Metric = c("Log loss", "Brier score"), Original = validation_num(f),
                       "Gap only" = validation_num(b), Difference = sprintf("%+.4f", delta),
                       "95% interval" = shown, check.names = FALSE),
    crosses_zero = crosses_zero)
}

validation_ui <- function(id) {
  ns <- NS(id)
  card <- function(title, ...) tags$section(class = "card", h3(title), ...)
  table <- function(id) div(class = "table-responsive", tableOutput(ns(id)))
  tabPanel("Model Validation", value = "validation",
    div(class = "validation",
      tags$style(HTML("
        .explorer-tabs .tab-content { padding-top:16px; }
        .validation-controls, .validation-cards { display:grid; grid-template-columns:repeat(3,minmax(0,1fr)); gap:12px; }
        .validation-controls .form-group { width:100%; }
        .validation-cards .card { padding:12px 16px; }
        .validation-cards strong { display:block; font-size:24px; }
        .validation-cards small { color:#475569; }
        .validation-panels { display:grid; grid-template-columns:minmax(0,3fr) minmax(0,2fr); gap:16px; align-items:start; }
        .validation-panels > .card { min-width:0; }
        .validation h3 { text-transform:none; color:#0f172a; font-size:16px; letter-spacing:0; }
        .validation summary { cursor:pointer; font-weight:700; }
        .validation .validation-detail { margin-top:16px; }
        .validation .validation-detail h4 { font-size:14px; color:#334155; }
        .validation .table-responsive { border:0; max-width:100%; overflow-x:auto; }
        .validation .support-table { max-width:580px; text-align:center; font-variant-numeric:tabular-nums; }
        .validation .support-table thead th { text-align:center; }
        .validation .support-table tbody th { text-align:left; }
        @media(max-width:900px) {
          .validation-panels { grid-template-columns:minmax(0,1fr); gap:0; }
        }
        @media(max-width:600px) {
          .validation-controls, .validation-cards { grid-template-columns:1fr; gap:0; }
          .validation-panels .table th, .validation-panels .table td { padding:6px 4px; white-space:normal; }
        }
      ")),
      div(class = "validation-controls",
          selectInput(ns("season"), "Evaluation season", setNames(names(VALIDATION_SEASONS), VALIDATION_SEASONS), width = "100%"),
          selectInput(ns("model"), "Model version", setNames(names(VALIDATION_MODELS), VALIDATION_MODELS), width = "100%"),
          selectInput(ns("outcome"), "Outcome", setNames(names(VALIDATION_OUTCOMES), VALIDATION_OUTCOMES), width = "100%")),
      uiOutput(ns("summary")),
      div(class = "validation-panels",
        card("Do the probabilities match what happened?",
          plotOutput(ns("calibration"), height = "270px"),
          p(class = "ctl-help", "The closer the dots, the closer the prediction was to what happened.")),
        card("Does it beat gap alone?",
          p("Original model and gap-only baseline on the same scored matchups."),
          table("comparison"),
          p(class = "ctl-help", "Lower log loss and Brier score are better. A difference interval crossing zero indicates uncertain improvement."),
          textOutput(ns("difference_note")))),
      card("Where do we have comparable matchups?",
        uiOutput(ns("support")),
        p(class = "ctl-help", "Counts show where training examples with known outcomes exist. Predictive accuracy is measured in the evaluation above.")),
      p("Applies to dry, green-flag pit cycles where the rival pits one to three laps later. A matchup is one chaser\u2013rival pit cycle."),
      tags$details(class = "card", tags$summary("How we tested"),
        div(class = "validation-detail",
          h4("Original-model evaluation"),
          p("Training in 2018\u20132023 estimated coefficients. The 2024 primary outcome guided specification selection. Coefficients fitted on 2018\u20132024 then stayed fixed for both evaluation seasons."),
          table("timeline"),
          table("season_results"), table("bins"),
          p("Brier score is mean squared probability error. Log loss penalizes confident errors more heavily. Saved 95% difference intervals use paired whole-race bootstrap resamples with the fitted models held fixed."),
          p("Scoring excludes missing follow-up outcomes or missing predictions. Four eligible 2026 Sepang matchups use same-race pit-lane information. The 2025 cohort has no cases of this fallback."),
          h4("Position-based model (final_position_v2) \u00b7 training-season checks"),
          p("Each season from 2018 to 2023 was left out in turn. All models scored the same matchups within each outcome. The folds reused precomputed circuit inputs. An independent evaluation of the position-based model remains outstanding."),
          table("cv_summary"), table("cv_seasons"),
          h4("Software calculation checks"),
          uiOutput(ns("verification_status")), table("verification")))))
}

validation_server <- function(id, evidence, explorer, delay) {
  moduleServer(id, function(input, output, session) {
    outcome <- reactive(req(input$outcome))
    model <- reactive(req(input$model))
    season <- reactive(req(input$season))
    rates <- reactive(validation_rows(evidence$scores, outcome(), model()))
    bins <- reactive(validation_rows(evidence$bins, outcome(), model(), season()))
    output$summary <- renderUI({
      x <- rates()[rates()$split == season(), ]
      validate(need(nrow(x) == 1L, "Saved results are unavailable for this selection."))
      stat <- function(label, value, note = NULL) div(class = "card", span(label), strong(value), tags$small(note))
      div(class = "validation-cards",
        stat("Scored matchups", x$scored_pairs, sprintf("Across %d races", x$scored_races)),
        stat("Average prediction", validation_pct(x$mean_prediction)),
        stat("Observed success", validation_pct(x$observed_rate)))
    })
    output$calibration <- renderPlot({
      x <- bins()
      validate(need(nrow(x) > 0L, "Calibration results are unavailable for this selection."))
      labels <- sprintf("%s (n = %d)", validation_bin_label(x$bin), x$n)
      x$row <- factor(labels, levels = rev(labels[order(x$bin)]))
      colours <- c(Predicted = "#2563eb", Observed = "#9a3412")
      ggplot(x, aes(y = row)) +
        geom_segment(aes(x = mean_prediction, xend = observed_rate, yend = row), colour = "#94a3b8", linewidth = 0.9) +
        geom_point(aes(x = mean_prediction, colour = "Predicted", shape = "Predicted"), size = 4) +
        geom_point(aes(x = observed_rate, colour = "Observed", shape = "Observed"), size = 2.7) +
        scale_colour_manual(values = colours, breaks = names(colours)) +
        scale_shape_manual(values = c(Predicted = 16, Observed = 18), breaks = names(colours)) +
        scale_x_continuous(limits = c(0, 1), breaks = seq(0, 1, .2), labels = function(v) sprintf("%.0f%%", 100 * v)) +
        labs(x = "Success rate", y = NULL, colour = NULL, shape = NULL) +
        theme_minimal(base_size = 12) +
        theme(legend.position = "top", legend.justification = "left", panel.grid.minor = element_blank(),
              axis.text = element_text(colour = "#334155"))
    }, res = 96, alt = "Paired predicted and observed percentages by probability band. Each row gives the scored matchup count. Values are also in How we tested.")
    output$bins <- renderTable({
      x <- bins()
      data.frame("Prediction band" = validation_bin_label(x$bin), Predicted = validation_pct(x$mean_prediction),
                 Observed = validation_pct(x$observed_rate), "Scored matchups" = x$n, Races = x$races, check.names = FALSE)
    }, striped = TRUE)
    output$timeline <- renderTable({
      stages <- c("train_2018_2023", "tune_2024", "test_2025", "transfer_2026")
      validate(need(nrow(evidence$coverage) > 0L, "Timeline counts are unavailable."))
      coverage <- evidence$coverage[match(stages, evidence$coverage$split), ]
      training <- validation_rows(evidence$training, outcome(), "final_v1")
      tuning <- evidence$tuning[evidence$tuning$model_id == "baseline_gap_v1", ]
      evaluated <- rates()
      validate(need(nrow(training) && nrow(evaluated), "Timeline counts are unavailable."))
      scored <- evaluated[match(names(VALIDATION_SEASONS), evaluated$split), ]
      data.frame(Season = c("2018\u20132023", "2024", "2025", "2026"),
                 Stage = c("Training", "Tuning", "Held-out test", "Descriptive transfer"),
                 "Eligible matchups" = coverage$pairs,
                 "Known outcomes or scored matchups" = c(training$pairs,
                   if (outcome() == "success_h3" && nrow(tuning)) tuning$scored_pairs[1] else NA_integer_, scored$scored_pairs),
                 check.names = FALSE)
    }, striped = TRUE, na = "\u2014")
    output$season_results <- renderTable({
      x <- rates()
      data.frame(Season = unname(VALIDATION_SEASONS[x$split]), "Scored matchups" = x$scored_pairs,
                 Races = x$scored_races, Predicted = validation_pct(x$mean_prediction),
                 Observed = validation_pct(x$observed_rate), "Missing outcomes" = x$missing_outcome,
                 "Missing predictions on known outcomes" = x$missing_prediction_any_model, check.names = FALSE)
    }, striped = TRUE)
    comparison <- reactive(validation_comparison(
      validation_rows(evidence$scores, outcome(), season = season()),
      validation_rows(evidence$intervals, outcome(), season = season())))
    output$comparison <- renderTable({
      x <- comparison()
      validate(need(!is.null(x), "A same-cohort comparison is unavailable."))
      x$table
    }, striped = TRUE)
    output$difference_note <- renderText({
      x <- comparison()
      if (isTRUE(x$crosses_zero)) "The log-loss interval includes zero."
    })
    output$support <- renderUI({
      group <- delay()
      counts <- training_support(explorer, outcome(), group)
      shades <- grDevices::colorRamp(c("#eff6ff", "#bfdbfe", "#7fb7eb"))
      top <- max(1L, counts)
      cell <- function(n) {
        fill <- if (n > 0) grDevices::rgb(shades(sqrt(n / top)), maxColorValue = 255) else "#f1f5f9"
        tags$td(style = paste0("background:", fill), if (n > 0) n else "0 \u00b7 none")
      }
      tagList(p(sprintf("Rival pits %s \u00b7 %s", DELAY_LABELS[[group]], VALIDATION_OUTCOMES[[outcome()]])),
        tags$table(class = "table support-table", `aria-label` = "Known training matchups by starting gap and cars between drivers",
          tags$thead(tags$tr(tags$th(scope = "col", "Starting gap"),
            lapply(car_group_label(colnames(counts)), function(name) tags$th(scope = "col", name)))),
          tags$tbody(lapply(seq_len(nrow(counts)), function(i)
            tags$tr(tags$th(scope = "row", rownames(counts)[i]), lapply(counts[i, ], cell))))))
    })
    output$cv_summary <- renderTable({
      x <- validation_rows(evidence$cv, outcome())
      n <- x$scored_matchups[x$model_id == DEFAULT_MODEL]
      labels <- c(VALIDATION_MODELS, final_position_v2 = "Position-based model (final_position_v2)")
      validate(need(length(n) == 1L, "Training-season results are unavailable."))
      data.frame(Model = unname(labels[x$model_id]), "Scored matchups" = x$scored_matchups,
                 Races = x$races, "Log loss" = validation_num(x$log_loss),
                 "Brier score" = validation_num(x$brier), check.names = FALSE)
    }, striped = TRUE)
    output$cv_seasons <- renderTable({
      x <- validation_rows(evidence$cv_seasons, outcome())
      validate(need(nrow(x) > 0L, "Training-season results are unavailable."))
      wide <- reshape(x[c("season", "scored_matchups", "races", "model_id", "log_loss")], direction = "wide",
                      idvar = c("season", "scored_matchups", "races"), timevar = "model_id")
      data.frame("Training season left out" = wide$season, "Scored matchups" = wide$scored_matchups,
                 Races = wide$races, "Gap-only log loss" = validation_num(wide$log_loss.baseline_gap_v1),
                 "Original log loss" = validation_num(wide$log_loss.final_v1),
                 "Position-based log loss" = validation_num(wide$log_loss.final_position_v2), check.names = FALSE)
    }, striped = TRUE)
    receipt <- evidence$receipt
    current <- nrow(receipt) > 0L && isTRUE(all(receipt$fingerprint == evidence$fingerprint))
    output$verification_status <- renderUI({
      if (!nrow(receipt)) return(p("A calculation check receipt is unavailable."))
      if (!current) return(p("The saved calculation checks are for an earlier version."))
      p(sprintf("%d passed \u00b7 %s", sum(receipt$status == "Passed"), receipt$date[1]))
    })
    output$verification <- renderTable({
      req(current)
      setNames(receipt[c("check", "status")], c("Check", "Status"))
    }, striped = TRUE)
    for (name in c("timeline", "bins", "season_results", "cv_summary", "cv_seasons", "verification_status", "verification"))
      outputOptions(output, name, suspendWhenHidden = FALSE)
  })
}
