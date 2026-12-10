# Loaded by test_explorer.R after the existing prediction checks.
reference <- fread(file.path(repo, "R/output/training_runs/common_h3/crossings_point.csv"))
for (g in c("d1", "d23")) for (prob in c(.5, .25)) {
  expected <- reference[model_id == "final_v1" & delay_group == g & threshold == prob, crossing_gap_sec]
  actual <- cross[[g]][[if (prob == .5) "p50" else "p25"]]
  check(sprintf("Full-precision %.0f%% threshold (%s)", 100 * prob, g), abs(actual - expected) < 5e-6,
        sprintf("%.12f s", expected), sprintf("%.12f s", actual))
}
check("Both navigation tabs exist and Predictions opens first", {
  markup <- as.character(app$ui)
  grepl('data-value="predictions"', markup, fixed = TRUE) &&
    grepl('data-value="validation"', markup, fixed = TRUE) &&
    grepl('class="active">[[:space:]]*<a[^>]+data-value="predictions"', markup) &&
    regexpr(">Predictions</a>", markup, fixed = TRUE) < regexpr(">Model Validation</a>", markup, fixed = TRUE)
})

evidence <- app$VALIDATION
locked_scores <- read.csv(file.path(repo, "R/output/locked/heldout_scores.csv"))
locked_bins <- lapply(names(VALIDATION_SEASONS), function(split) {
  read.csv(file.path(repo, "evaluation", "locked_results", split, "calibration.csv"))
})
names(locked_bins) <- names(VALIDATION_SEASONS)
rendered <- function(value) paste(as.character(value), collapse = " ")
testServer(app$validation_server, args = list(evidence = evidence), {
  for (oc in names(VALIDATION_OUTCOMES)) for (id in names(VALIDATION_MODELS)) for (split in names(VALIDATION_SEASONS)) {
    session$setInputs(outcome = oc, model = id, season = split)
    b <- bins()
    r <- rates()
    ref_bins <- validation_rows(locked_bins[[split]], oc, id)
    ref <- validation_rows(locked_scores, oc, id, split)
    active <- validation_rows(r, season = split)
    bin_fields <- names(ref_bins)
    check(sprintf("Calibration, percentages and score reconciliation (%s, %s, %s)", split, id, oc),
      nrow(b) == nrow(ref_bins) && nrow(r) == 2L &&
        identical(unname(as.matrix(b[bin_fields])), unname(as.matrix(ref_bins))) &&
        identical(unname(as.matrix(active[names(ref)])), unname(as.matrix(ref))) &&
        sum(b$n) == active$scored_pairs &&
        active$scored_pairs + active$missing_outcome + active$missing_prediction_any_model == active$eligible_pairs &&
        abs(weighted.mean(b$mean_prediction, b$n) - active$mean_prediction) < 1e-12 &&
        abs(weighted.mean(b$observed_rate, b$n) - active$observed_rate) < 1e-12 &&
        all(b$races <= pmin(b$n, active$scored_races)) &&
        all(vapply(validation_pct(b$mean_prediction), grepl, logical(1), output$bins, fixed = TRUE)) &&
        grepl(validation_pp(active$calibration_bias), output$season_counts, fixed = TRUE),
      sprintf("%d pairs / %d races, %s predicted, %s observed", ref$scored_pairs, ref$scored_races,
              validation_pct(ref$mean_prediction), validation_pct(ref$observed_rate)),
      sprintf("%d pairs / %d races, %s predicted, %s observed", sum(b$n), active$scored_races,
              validation_pct(weighted.mean(b$mean_prediction, b$n)), validation_pct(weighted.mean(b$observed_rate, b$n))))
  }
  for (oc in names(VALIDATION_OUTCOMES)) for (split in names(VALIDATION_SEASONS)) {
    session$setInputs(outcome = oc, season = split)
    ref <- read.csv(file.path(repo, "evaluation", "locked_results", split, "metric_intervals.csv"))
    ref <- subset(ref, outcome == oc & model_id == "final_v1")
    ref <- ref[match(c("brier_minus_baseline", "log_loss_minus_baseline"), ref$metric), ]
    expected <- validation_ci(ref$p_lo, ref$p_hi)
    actual <- comparison()[1:2, "95% paired interval"]
    check(sprintf("Paired intervals and zero-crossing interpretation (%s, %s)", split, oc),
          identical(expected, actual) && all(ref$p_lo < 0 & ref$p_hi > 0) &&
            grepl("insufficient evidence", rendered(output$comparison_note), fixed = TRUE) &&
            grepl("precomputed circuit inputs", rendered(output$cv_summary), fixed = TRUE) &&
            grepl("Final log loss", output$cv_seasons, fixed = TRUE),
          paste(expected, collapse = " / "), paste(actual, collapse = " / "))
  }
  session$setInputs(outcome = "success_common_h3", model = "final_v1", season = "test")
  check("Validation plots render through Shiny", length(output$calibration) > 0 && length(output$season_rates) > 0)
})

missing <- validation_load(tempdir())
testServer(app$validation_server, args = list(evidence = missing), {
  session$setInputs(outcome = "success_common_h3", model = "final_v1", season = "test")
  check("Missing evaluation files leave the panel usable",
        grepl("Outcome unavailable", rendered(output$choose_outcome), fixed = TRUE) &&
          grepl("Scored counts unavailable", rendered(output$timeline), fixed = TRUE) &&
          grepl("No verification run", rendered(output$verification_status), fixed = TRUE) &&
          grepl("Unavailable", output$season_counts, fixed = TRUE))
})
stale <- evidence
stale$receipt <- data.frame(fingerprint = "older-source")
testServer(app$validation_server, args = list(evidence = stale), {
  check("Stale verification cannot show a passing status",
        grepl("stale", rendered(output$verification_status), fixed = TRUE) &&
          !grepl("passed", rendered(output$verification_status), fixed = TRUE))
})
