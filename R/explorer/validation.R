# Presentation of committed aggregate evidence. This module never scores pairs or fits models.
VALIDATION_MODELS <- c(final_v1 = "Final model", baseline_gap_v1 = "Gap-only baseline")
VALIDATION_OUTCOMES <- c(success_common_h3 = "Common-lap success", success_h3 = "Own-lap success")
VALIDATION_SEASONS <- c(test = "2025 held-out test", transfer = "2026 transfer evaluation")
VALIDATION_COLOURS <- c(final_v1 = "#2563eb", baseline_gap_v1 = "#475569")

validation_paths <- function(root, standalone = FALSE) {
  locked <- function(split, file) file.path("evaluation", "locked_results", split, file)
  repo <- c(scores = "R/output/locked/heldout_scores.csv",
            test_calibration = locked("test", "calibration.csv"),
            transfer_calibration = locked("transfer", "calibration.csv"),
            test_intervals = locked("test", "metric_intervals.csv"),
            transfer_intervals = locked("transfer", "metric_intervals.csv"),
            coverage = "R/output/coverage/core_scope_races_by_split.csv",
            training = "R/output/models/fit_summary.csv",
            tuning = "R/output/tuning/tune_metrics.csv",
            cv = "R/output/sensitivity/season_cv.csv",
            cv_seasons = "R/output/sensitivity/season_cv_by_season.csv")
  local <- c("heldout_scores.csv", "test_calibration.csv", "transfer_calibration.csv",
             "test_metric_intervals.csv", "transfer_metric_intervals.csv",
             basename(repo[6:10]))
  setNames(file.path(root, if (standalone) file.path("data", "validation", local) else repo), names(repo))
}

validation_fingerprint <- function(root, standalone = FALSE) {
  code <- if (standalone) {
    c("app.R", "model.R", "model_core.R", "validation.R", "data/pairs_train.csv",
      "data/window_grid.csv", "data/run.json")
  } else {
    c("R/explorer/app.R", "R/explorer/model.R", "R/explorer/validation.R",
      "R/setup.R", "R/03_model.R", "R/04_window.R", "R/output/derived/pairs.csv",
      "R/output/app/window_grid.csv")
  }
  paths <- c(file.path(root, code), validation_paths(root, standalone))
  if (!all(file.exists(paths))) return(NA_character_)
  # Normalize line endings so a checkout using CRLF can verify the same receipt.
  tmp <- tempfile()
  on.exit(unlink(tmp))
  contents <- lapply(paths, readLines, warn = FALSE, encoding = "UTF-8")
  writeBin(charToRaw(paste(unlist(Map(c, basename(paths), contents), use.names = FALSE), collapse = "\n")), tmp)
  unname(tools::md5sum(tmp))
}

validation_read <- function(path, columns) {
  if (!file.exists(path)) return(NULL)
  tryCatch({
    x <- utils::read.csv(path, stringsAsFactors = FALSE)
    if (all(columns %in% names(x))) x else NULL
  }, error = function(e) NULL)
}

validation_load <- function(root, standalone = FALSE) {
  paths <- validation_paths(root, standalone)
  read <- function(key, cols) validation_read(paths[[key]], cols)
  by_season <- function(suffix, cols) {
    rows <- lapply(names(VALIDATION_SEASONS), function(split) {
      x <- read(paste(split, suffix, sep = "_"), cols)
      if (NROW(x)) transform(x, split = split)
    })
    do.call(rbind, rows)
  }
  counts <- c("eligible_pairs", "missing_outcome", "missing_prediction_any_model", "scored_pairs", "scored_races")
  scores <- read("scores", c("split", "outcome", "model_id", "mean_prediction", "observed_rate",
                            "brier", "log_loss", "calibration_bias", counts))
  if (NROW(scores)) scores <- subset(scores, scored_pairs > 0 & is.finite(mean_prediction) & is.finite(observed_rate))
  calibration <- by_season("calibration", c("outcome", "model_id", "bin", "n", "races", "mean_prediction", "observed_rate"))
  if (NROW(calibration)) calibration <- subset(calibration, n > 0 & bin %in% 1:5 &
                                               is.finite(mean_prediction) & is.finite(observed_rate))
  receipt <- validation_read(file.path(root, if (standalone) "data/validation/verification.csv"
                                      else "R/explorer/verification.csv"),
                             c("check", "status", "expected", "calculated", "date", "fingerprint", "total"))
  list(scores = scores, calibration = calibration,
       intervals = by_season("intervals", c("outcome", "model_id", "metric", "estimate", "p_lo", "p_hi", "resamples")),
       coverage = read("coverage", c("split", "pairs", "races")),
       training = read("training", c("outcome", "model_id", "pairs", "races")),
       tuning = read("tuning", c("model_id", "scored_pairs", "scored_races")),
       cv = read("cv", c("outcome", "model_id", "pairs", "races", "diff_lo", "diff_hi", "log_loss_minus_baseline", "brier_minus_baseline")),
       cv_seasons = read("cv_seasons", c("outcome", "held_out_season", "pairs", "races", "baseline_gap_v1", "final_v1")),
       receipt = receipt, fingerprint = if (NROW(receipt)) validation_fingerprint(root, standalone) else NA_character_)
}

validation_rows <- function(x, oc = NULL, model = NULL, season = NULL) {
  if (!NROW(x)) return(data.frame())
  if (!is.null(oc)) x <- x[x$outcome %in% oc, , drop = FALSE]
  if (!is.null(model)) x <- x[x$model_id %in% model, , drop = FALSE]
  if (!is.null(season)) x <- x[x$split %in% season, , drop = FALSE]
  x
}

validation_pct <- function(x) sprintf("%.2f%%", 100 * x)
validation_pp <- function(x) sprintf("%+.2f pp", 100 * x)
validation_num <- function(x) sprintf("%.4f", x)
validation_ci <- function(lo, hi) sprintf("[%+.4f, %+.4f]", lo, hi)
validation_choices <- function(labels, available) {
  labels <- labels[names(labels) %in% available]
  setNames(names(labels), unname(labels))
}

validation_ui <- function(id) {
  ns <- NS(id)
  card <- function(title, ...) tags$section(class = "card", h3(title), ...)
  tabPanel("Model Validation", value = "validation",
    div(class = "validation",
      tags$style(HTML("
        .explorer-tabs .tab-content { padding-top: 16px; }
        .validation .validation-stage { border-top: 4px solid #64748b; background: #f8fafc; padding: 10px 12px; }
        .validation .validation-stage strong { display: block; }
        .validation .validation-stage small { display: block; margin-top: 6px; color: #475569; }
        .validation .validation-timeline { display: grid; grid-template-columns: repeat(2, 1fr) auto repeat(2, 1fr); gap: 10px; }
        .validation .validation-freeze { align-self: center; max-width: 90px; text-align: center; font-weight: 600; }
        .validation .validation-details { margin-top: 12px; }
        .validation .validation-plot { max-width: 680px; margin: 0 auto; }
        .validation .validation-plot img { max-width: 100%; }
        .validation .validation-legend { margin: 0; }
        .validation .validation-controls { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 12px; }
        .validation .validation-controls > div { min-width: 0; }
        .validation .validation-controls .shiny-input-container { width: 100%; }
        .validation .table-responsive { border: 0; max-width: 100%; overflow-x: auto; }
        @media (max-width: 740px) {
          .validation .validation-timeline, .validation .validation-controls { grid-template-columns: 1fr; }
          .validation .validation-freeze { max-width: none; text-align: left; }
        }
      ")),
      p("See how closely predicted undercut probabilities matched observed success, how the final model compares with a gap-only baseline, and which calculations the app has verified."),
      div(class = "validation-controls", uiOutput(ns("choose_outcome")), uiOutput(ns("choose_model")),
          uiOutput(ns("choose_season"))),
      p(class = "sub", "The season filter applies to calibration and model comparison. The bar chart always shows both evaluation seasons where available."),
      card("Training and testing timeline",
        uiOutput(ns("timeline")),
        p(class = "validation-details", "Keeping evaluation outcomes separate from model development helps assess generalizability. Overfitting and issues with how inputs are measured can still affect the results."),
        p("The locked evaluations used coefficients fitted once on 2018 to 2024 after selection. The prediction sliders use the 2018 to 2023 report fit. The two fits use the same selected specification.")),
      card("Calibration",
        p("Each point groups similar predicted probabilities. Its position uses the group's actual mean prediction, and its area shows the number of scored pairs."),
        uiOutput(ns("calibration_legend")),
        div(class = "validation-plot", plotOutput(ns("calibration"), height = "440px",
            hover = hoverOpts(ns("calibration_hover"), delay = 80, delayType = "throttle")),
            textOutput(ns("hover_detail"))),
        p("Points below the diagonal indicate overprediction. Points above it indicate underprediction. Small groups provide less evidence. The locked outputs provide counts for these groups."),
        tags$details(class = "about validation-details", tags$summary("Calibration point data"),
                     div(class = "table-responsive", tableOutput(ns("bins"))))),
      card("Predicted versus observed success across unseen seasons",
        div(class = "validation-plot", plotOutput(ns("season_rates"), height = 310)),
        div(class = "table-responsive", tableOutput(ns("season_counts"))),
        p("A positive difference means the model overpredicted on average. Agreement in the averages can still hide errors in individual predictions. The 2026 sample is substantially smaller.")),
      card("Statistical model performance comparison",
        uiOutput(ns("comparison_n")),
        div(class = "table-responsive", tableOutput(ns("comparison"))),
        uiOutput(ns("comparison_note")),
        p("Brier score is the mean squared probability error. Log loss penalizes confident errors more strongly. Lower is better for both. Calibration bias is predicted minus observed success, with values closer to zero preferred."),
        tags$details(class = "about validation-details", tags$summary("Stability within 2018 to 2023"),
          uiOutput(ns("cv_summary")), div(class = "table-responsive", tableOutput(ns("cv_seasons"))))),
      card("Automated calculation verification",
        p("These checks verify that the software reproduces reference calculations. Predictive accuracy is measured in the evaluation above."),
        uiOutput(ns("verification_status")),
        tags$details(class = "about validation-details", tags$summary("Individual check results"),
          div(class = "table-responsive", tableOutput(ns("verification"))))),
      card("Limitations",
        tags$ul(
          tags$li("Common-lap success requires the chaser to be ahead at their stop lap plus four and at each of the next three lap boundaries. Own-lap success starts at the later out-lap and also requires being ahead through the next three boundaries."),
          tags$li("Interrupted or missing follow-up is excluded from scoring. High-probability groups can have only a few pairs, and pairs in the same race can share race conditions."),
          tags$li("Four eligible 2026 Sepang pairs use pit-lane information from the same race. The 2025 core cohort has no cases of that fallback. Season cross-validation also used precomputed circuit inputs."),
          tags$li("Teams chose when to pit. Traffic is imperfectly measured, and factors such as tyre compounds or team orders can influence outcomes. These are historical associations conditional on the modeled situations and a rival response within one to three laps.")
        ))))
}

validation_plot_theme <- function() {
  theme_minimal(base_size = 13) +
    theme(text = element_text(colour = "#0f172a"), panel.grid.minor = element_blank(),
          plot.margin = margin(12, 16, 12, 16))
}

validation_comparison <- function(scored, intervals) {
  base <- validation_rows(scored, model = "baseline_gap_v1")
  final <- validation_rows(scored, model = "final_v1")
  counts <- c("eligible_pairs", "missing_outcome", "missing_prediction_any_model", "scored_pairs", "scored_races")
  if (nrow(base) != 1L || nrow(final) != 1L || anyNA(rbind(base[counts], final[counts])) ||
      !all(unlist(base[counts]) == unlist(final[counts])) ||
      abs(base$observed_rate - final$observed_rate) > 1e-12) return(NULL)
  metrics <- c("brier", "log_loss", "calibration_bias")
  b <- unlist(base[metrics], use.names = FALSE)
  f <- unlist(final[metrics], use.names = FALSE)
  delta <- f - b
  ranking <- c(delta[1:2], abs(f[3]) - abs(b[3]))
  limits <- validation_rows(intervals, model = "final_v1")
  ci <- rep("Unavailable", 3)
  if (nrow(limits)) {
    idx <- match(paste0(metrics[1:2], "_minus_baseline"), limits$metric)
    valid <- !is.na(idx) & is.finite(limits$p_lo[idx]) & is.finite(limits$p_hi[idx]) &
      abs(limits$estimate[idx] - delta[1:2]) < 1e-10
    ci[which(valid)] <- validation_ci(limits$p_lo[idx[valid]], limits$p_hi[idx[valid]])
  }
  data.frame(Metric = c("Brier score", "Log loss", "Calibration bias"),
    Baseline = c(validation_num(b[1:2]), validation_pp(b[3])),
    Final = c(validation_num(f[1:2]), validation_pp(f[3])),
    "Final minus baseline" = c(sprintf("%+.4f", delta[1:2]), validation_pp(delta[3])),
    "Lower error" = ifelse(abs(ranking) < 1e-12, "Tie", ifelse(ranking < 0, "Final", "Baseline")),
    "95% paired interval" = ci, check.names = FALSE)
}

validation_server <- function(id, evidence) {
  moduleServer(id, function(input, output, session) {
    scores <- evidence$scores
    calibration <- evidence$calibration
    available <- unique(rbind(
      if (NROW(scores)) scores[c("outcome", "model_id", "split")],
      if (NROW(calibration)) calibration[c("outcome", "model_id", "split")]))
    choose <- function(id, label, labels, valid) {
      choices <- validation_choices(labels, valid)
      if (!length(choices)) return(p(sprintf("%s unavailable.", label)))
      selected <- isolate(input[[id]])
      selectInput(session$ns(id), label, choices,
                  selected = if (length(selected) && selected %in% choices) selected else choices[[1L]])
    }
    output$choose_outcome <- renderUI(choose("outcome", "Outcome", VALIDATION_OUTCOMES, available$outcome))
    outcome <- reactive(if (length(input$outcome)) input$outcome else names(VALIDATION_OUTCOMES)[1L])
    output$choose_model <- renderUI(choose("model", "Model", VALIDATION_MODELS,
                                          validation_rows(available, outcome())$model_id))
    model <- reactive(if (length(input$model)) input$model else names(VALIDATION_MODELS)[1L])
    output$choose_season <- renderUI(choose("season", "Evaluation season", VALIDATION_SEASONS,
                                           validation_rows(available, outcome(), model())$split))
    season <- reactive(if (length(input$season)) input$season else names(VALIDATION_SEASONS)[1L])
    bins <- reactive(validation_rows(calibration, outcome(), model(), season()))
    rates <- reactive({
      x <- validation_rows(scores, outcome(), model())
      if (nrow(x)) x[order(match(x$split, names(VALIDATION_SEASONS))), ] else x
    })
    compared <- reactive(validation_rows(scores, outcome(), season = season()))

    output$timeline <- renderUI({
      stage <- function(years, name, purpose, key, scored = NULL, colour = "#64748b") {
        x <- evidence$coverage
        cohort <- if (NROW(x)) x[x$split == key, ] else NULL
        div(class = "validation-stage", style = paste0("border-top-color:", colour),
          strong(years), strong(name), div(purpose),
          if (NROW(cohort) == 1) tags$small(sprintf("%d eligible pairs across %d races", cohort$pairs, cohort$races)),
          tags$small(if (length(scored)) scored else "Scored counts unavailable for this outcome."))
      }
      scored <- function(n, r) sprintf("%d scored pairs across %d races", n, r)
      train <- validation_rows(evidence$training, outcome(), "final_v1")
      tune <- if (outcome() == "success_h3") validation_rows(evidence$tuning, model = "baseline_gap_v1") else data.frame()
      eval_count <- function(split) {
        x <- validation_rows(rates(), season = split)
        if (nrow(x) == 1L) scored(x$scored_pairs, x$scored_races)
      }
      div(class = "validation-timeline",
        stage("2018 to 2023", "Training", "Estimate model coefficients.", "train_2018_2023",
              if (nrow(train) == 1) scored(train$pairs, train$races), "#64748b"),
        stage("2024", "Tuning", "Select the specification using own-lap success.", "tune_2024",
              if (nrow(tune) == 1) scored(tune$scored_pairs, tune$scored_races), "#9a6700"),
        div(class = "validation-freeze", "Model frozen"),
        stage("2025", "Held-out testing", "Evaluate frozen predictions on unseen outcomes.", "test_2025", eval_count("test"), "#2563eb"),
        stage("2026", "Transfer evaluation", "Check another season without retraining.", "transfer_2026", eval_count("transfer"), "#2563eb"))
    })

    bin_label <- function(x) sprintf("%s%d%%, %d%%]", ifelse(x == 1, "[", "("), 20 * (x - 1), 20 * x)
    output$calibration_legend <- renderUI({
      req(nrow(bins()) > 0)
      p(class = "validation-legend",
        span(class = "dot", style = paste0("background:", VALIDATION_COLOURS[[model()]])),
        VALIDATION_MODELS[[model()]], " | ", VALIDATION_SEASONS[[season()]],
        " | Dashed line shows perfect calibration")
    })
    output$calibration <- renderPlot({
      x <- bins()
      validate(need(nrow(x), "Calibration results are unavailable for this selection."))
      ggplot(x, aes(mean_prediction, observed_rate, size = n)) +
        geom_abline(slope = 1, intercept = 0, colour = "#64748b", linetype = "dashed") +
        geom_point(colour = VALIDATION_COLOURS[[model()]], alpha = .84) +
        scale_size_area(max_size = 13, guide = "none") +
        scale_x_continuous(breaks = seq(0, 1, .2), labels = function(x) sprintf("%.0f%%", 100 * x)) +
        scale_y_continuous(breaks = seq(0, 1, .2), labels = function(x) sprintf("%.0f%%", 100 * x)) +
        coord_fixed(xlim = c(0, 1), ylim = c(0, 1), expand = FALSE, clip = "off") +
        labs(x = "Mean predicted probability of undercut success", y = "Observed undercut success rate") +
        validation_plot_theme()
    }, res = 96, alt = "Mean predicted probability against observed success, with a dashed perfect-calibration line.")
    output$hover_detail <- renderText({
      h <- input$calibration_hover
      x <- bins()
      if (is.null(h) || !nrow(x)) return("")
      hit <- nearPoints(x, h, xvar = "mean_prediction", yvar = "observed_rate", threshold = 20, maxpoints = 1)
      if (!nrow(hit)) return("")
      sprintf("%s | %s | %s | %s predicted | %s observed | %s bias | %d pairs across %d races",
              VALIDATION_MODELS[[model()]], VALIDATION_SEASONS[[season()]], bin_label(hit$bin),
              validation_pct(hit$mean_prediction), validation_pct(hit$observed_rate),
              validation_pp(hit$mean_prediction - hit$observed_rate), hit$n, hit$races)
    })
    output$bins <- renderTable({
      x <- bins()
      validate(need(nrow(x), "Calibration point data are unavailable."))
      data.frame(Group = bin_label(x$bin), Predicted = validation_pct(x$mean_prediction),
                 Observed = validation_pct(x$observed_rate), Bias = validation_pp(x$mean_prediction - x$observed_rate),
                 Pairs = x$n, Races = x$races)
    }, striped = TRUE)

    output$season_rates <- renderPlot({
      x <- rates()
      validate(need(nrow(x), "Season averages are unavailable for this selection."))
      bars <- data.frame(
        Season = factor(rep(x$split, 2L), levels = names(VALIDATION_SEASONS), labels = unname(VALIDATION_SEASONS)),
        Rate = c(x$mean_prediction, x$observed_rate),
        Series = factor(rep(c("Predicted", "Observed"), each = nrow(x)), levels = c("Predicted", "Observed")))
      dodge <- position_dodge(width = .7)
      ggplot(bars, aes(Season, Rate, fill = Series)) +
        geom_col(position = dodge, width = .62) +
        geom_text(aes(label = validation_pct(Rate), group = Series), position = dodge, vjust = -.5, size = 3.7) +
        scale_x_discrete(drop = FALSE) +
        scale_y_continuous(limits = c(0, 1), expand = expansion(mult = 0),
                           labels = function(x) sprintf("%.0f%%", 100 * x)) +
        scale_fill_manual(values = c(Predicted = "#2563eb", Observed = "#64748b")) +
        labs(x = NULL, y = "Success rate", fill = NULL) +
        validation_plot_theme() + theme(legend.position = "top")
    }, res = 96, alt = "Grouped bars for mean predicted and observed undercut success in 2025 and 2026.")
    output$season_counts <- renderTable({
      x <- rates()
      y <- match(names(VALIDATION_SEASONS), if (nrow(x)) x$split else character())
      data.frame(Season = unname(VALIDATION_SEASONS),
        "Predicted minus observed" = if (nrow(x)) ifelse(is.na(y), "Unavailable", validation_pp(x$calibration_bias[y])) else "Unavailable",
        "Scored pairs" = if (nrow(x)) x$scored_pairs[y] else NA,
        Races = if (nrow(x)) x$scored_races[y] else NA,
        "Missing outcomes" = if (nrow(x)) x$missing_outcome[y] else NA, check.names = FALSE)
    }, striped = TRUE, na = "-")

    comparison <- reactive(validation_comparison(compared(),
                           validation_rows(evidence$intervals, outcome(), season = season())))
    output$comparison_n <- renderUI({
      req(!is.null(comparison()))
      x <- compared()[1, ]
      p(sprintf("Both models used the same %d scored pairs across %d races. Of %d eligible pairs, %d lacked an outcome and %d more lacked a prediction from at least one model.",
                x$scored_pairs, x$scored_races, x$eligible_pairs, x$missing_outcome, x$missing_prediction_any_model))
    })
    output$comparison <- renderTable({
      x <- comparison()
      validate(need(!is.null(x), "A same-cohort comparison is unavailable for this selection."))
      x
    }, striped = TRUE)
    output$comparison_note <- renderUI({
      x <- req(comparison())
      limits <- validation_rows(evidence$intervals, outcome(), "final_v1", season())
      paired <- if (nrow(limits)) subset(limits, metric %in% c("brier_minus_baseline", "log_loss_minus_baseline"))
      shown <- head(x[["95% paired interval"]], 2) != "Unavailable"
      if (!any(shown) || !NROW(paired)) return(p("Paired uncertainty intervals are unavailable."))
      all_cross <- isTRUE(all(paired$p_lo <= 0 & paired$p_hi >= 0))
      p(sprintf("Intervals use %s paired whole-race bootstrap resamples with the fitted models held fixed.",
                format(paired$resamples[1], big.mark = ",")),
        if (all(shown) && all_cross) "Both intervals include zero, so this comparison gives insufficient evidence of superiority.")
    })
    output$cv_summary <- renderUI({
      x <- validation_rows(evidence$cv, outcome(), "final_v1")
      if (nrow(x) != 1L) return(p("Aggregate training-era cross-validation results unavailable."))
      p(sprintf(paste0("Each season from 2018 to 2023 was left out of the coefficient fit in turn. Across %d pairs from %d races, ",
                       "the final model's log loss differed from the gap-only baseline by %+.4f (95%% race-bootstrap interval %s) ",
                       "and Brier score by %+.4f."),
                x$pairs, x$races, x$log_loss_minus_baseline, validation_ci(x$diff_lo, x$diff_hi), x$brier_minus_baseline),
        "The folds used precomputed circuit inputs.")
    })
    output$cv_seasons <- renderTable({
      x <- validation_rows(evidence$cv_seasons, outcome())
      validate(need(nrow(x), "Season-by-season results are unavailable."))
      data.frame(Season = x$held_out_season, Pairs = x$pairs, Races = x$races,
        "Baseline log loss" = validation_num(x$baseline_gap_v1), "Final log loss" = validation_num(x$final_v1),
        "Final minus baseline" = sprintf("%+.4f", x$final_v1 - x$baseline_gap_v1), check.names = FALSE)
    }, striped = TRUE)

    receipt <- evidence$receipt
    current <- NROW(receipt) > 0L && !is.na(evidence$fingerprint) &&
      isTRUE(all(receipt$fingerprint == evidence$fingerprint))
    output$verification_status <- renderUI({
      if (!NROW(receipt)) return(p("No verification run is available for this version."))
      if (!current) return(p("The available verification run is stale. This version has not been fully verified."))
      passed <- sum(receipt$status == "Passed", na.rm = TRUE)
      failed <- sum(receipt$status == "Failed", na.rm = TRUE)
      skipped <- max(0, receipt$total[1] - passed - failed)
      p(sprintf("%d passed, %d failed, %d not executed. Run %s. Source fingerprint %s.",
                passed, failed, skipped, receipt$date[1], substr(evidence$fingerprint, 1L, 12L)))
    })
    output$verification <- renderTable({
      validate(need(current, "Run the explorer tests to generate a verification receipt for this version."))
      setNames(receipt[c("check", "status", "expected", "calculated")],
               c("Check", "Status", "Expected", "Calculated"))
    }, striped = TRUE, na = "-")
    # Native details toggles do not notify Shiny that these small outputs are visible.
    for (name in c("bins", "cv_summary", "cv_seasons", "verification")) {
      outputOptions(output, name, suspendWhenHidden = FALSE)
    }
  })
}
