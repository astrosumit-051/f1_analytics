# verify.R: check every R result table against the committed Python one.
#
#     Rscript R/verify.R
#
# Writes R/output/checks/comparison.csv: one row per table and column, with the
# number of rows compared, how many disagree beyond the tolerance and the largest
# difference. Two kinds of check:
#   * "exact": deterministic results (pairs, features, fits, windows, crossings, rates,
#     2024 scores, frozen predictions). R must agree to the stated tolerance.
#   * "noise": results that depend on random draws (bootstrap ranges, Monte Carlo
#     rates). R uses its own random numbers, so these agree only up to resampling
#     noise; the table records the largest difference. R/tools/exact_bootstrap_check.R
#     shows that with the Python draws the bootstrap ranges agree exactly.
# Held-out outcome columns are blanked in both pairs tables before they are compared.

if (!exists("ROOT")) source(Find(file.exists, file.path(c(".", "..", "../.."), "R", "setup.R")))
source(file.path(ROOT, "R", "compare.R"))

CHECKS <- list(
  # step, R file (under R/output), Python file (under the repository), key, columns, kind, tolerance,
  # and optionally a filter on the Python rows. A tolerance of 1.5e-6 is for values both sides
  # round to 6 decimals, where a value on a rounding boundary can differ in the last digit.
  list("pairs", "derived/pairs.csv", "data/derived/pairs.csv", "battle_id", NULL, "exact", 1e-9),
  list("pairs", "derived/no_response.csv", "data/derived/no_response.csv", c("event_id", "chaser", "leader", "chaser_stop_lap"), NULL, "exact", 1e-9),
  list("features", "derived/tuning_candidates.csv", "data/derived/tuning_candidates.csv", "battle_id", NULL, "exact", 1e-9),
  list("coverage", "coverage/core_scope_races_by_split.csv", "analysis/coverage/output/core_scope_races_by_split.csv", "split", NULL, "exact", 0),
  list("coverage", "coverage/core_scope_delay_by_split.csv", "analysis/coverage/output/core_scope_delay_by_split.csv", "split", NULL, "exact", 0),
  list("models", "models/coefficients.csv", "models/output/coefficients.csv", c("model_id", "outcome", "term"), NULL, "exact", 1.5e-6),
  list("models", "models/fit_summary.csv", "models/output/fit_summary.csv", c("model_id", "outcome"), NULL, "exact", 1e-3),
  list("window", "training_runs/common_h3/window_point.csv", "evaluation/training_runs/common_h3/window_grid.csv", c("model_id", "delay_group", "gap_sec"), "p_success", "exact", 2e-6),
  list("window", "training_runs/h3/window_point.csv", "evaluation/training_runs/h3/window_grid.csv", c("model_id", "delay_group", "gap_sec"), "p_success", "exact", 2e-6),
  list("window", "training_runs/common_h3/crossing_intervals.csv", "evaluation/training_runs/common_h3/crossing_intervals.csv", c("model_id", "delay_group", "threshold"), "crossing_gap_sec", "exact", 1e-6),
  list("window", "training_runs/h3/crossing_intervals.csv", "evaluation/training_runs/h3/crossing_intervals.csv", c("model_id", "delay_group", "threshold"), "crossing_gap_sec", "exact", 1e-6),
  list("bootstrap", "training_runs/common_h3/window_grid.csv", "evaluation/training_runs/common_h3/window_grid.csv", c("model_id", "delay_group", "gap_sec"), c("p_lo", "p_hi"), "noise", 0.05),
  list("bootstrap", "training_runs/h3/window_grid.csv", "evaluation/training_runs/h3/window_grid.csv", c("model_id", "delay_group", "gap_sec"), c("p_lo", "p_hi"), "noise", 0.05),
  list("bootstrap", "training_runs/common_h3/crossing_intervals.csv", "evaluation/training_runs/common_h3/crossing_intervals.csv", c("model_id", "delay_group", "threshold"), c("conditional_gap_lo_sec", "conditional_gap_hi_sec"), "noise", 0.15),
  list("bootstrap", "training_runs/h3/crossing_intervals.csv", "evaluation/training_runs/h3/crossing_intervals.csv", c("model_id", "delay_group", "threshold"), c("conditional_gap_lo_sec", "conditional_gap_hi_sec"), "noise", 0.15),
  list("bootstrap (Python draws)", "checks/exact_bootstrap/common_h3/window_grid.csv", "evaluation/training_runs/common_h3/window_grid.csv", c("model_id", "delay_group", "gap_sec"), c("p_success", "p_lo", "p_hi"), "exact", 2e-6),
  list("bootstrap (Python draws)", "checks/exact_bootstrap/common_h3/crossing_intervals.csv", "evaluation/training_runs/common_h3/crossing_intervals.csv", c("model_id", "delay_group", "threshold"), c("crossing_gap_sec", "conditional_gap_lo_sec", "conditional_gap_hi_sec", "draws_with_crossing", "draws"), "exact", 1e-6),
  list("bootstrap (Python draws)", "checks/exact_bootstrap/h3/window_grid.csv", "evaluation/training_runs/h3/window_grid.csv", c("model_id", "delay_group", "gap_sec"), c("p_success", "p_lo", "p_hi"), "exact", 2e-6),
  list("bootstrap (Python draws)", "checks/exact_bootstrap/h3/crossing_intervals.csv", "evaluation/training_runs/h3/crossing_intervals.csv", c("model_id", "delay_group", "threshold"), c("crossing_gap_sec", "conditional_gap_lo_sec", "conditional_gap_hi_sec", "draws_with_crossing", "draws"), "exact", 1e-6),
  list("sensitivity", "sensitivity/averaged_window.csv", "analysis/sensitivity/output/averaged_window.csv", c("outcome", "delay_group", "gap_sec"), c("p_medians", "p_averaged"), "exact", 1e-6),
  list("sensitivity", "sensitivity/averaged_crossings.csv", "analysis/sensitivity/output/averaged_crossings.csv", c("outcome", "delay_group", "threshold", "curve"), c("pairs", "races", "crossing_gap_sec"), "exact", 1e-6),
  list("sensitivity", "sensitivity/averaged_crossings.csv", "analysis/sensitivity/output/averaged_crossings.csv", c("outcome", "delay_group", "threshold", "curve"), c("lo_sec", "hi_sec"), "noise", 0.3),
  list("sensitivity", "sensitivity/horizon_window.csv", "analysis/sensitivity/output/horizon_window.csv", c("outcome", "delay_group", "gap_sec"), NULL, "exact", 1e-6),
  list("sensitivity", "sensitivity/horizon_crossings.csv", "analysis/sensitivity/output/horizon_crossings.csv", c("outcome", "delay_group", "threshold", "curve"), c("pairs", "races", "crossing_gap_sec", "status"), "exact", 1e-6),
  list("sensitivity", "sensitivity/horizon_rates.csv", "analysis/sensitivity/output/horizon_rates.csv", "scope", NULL, "exact", 1e-9),
  list("sensitivity", "sensitivity/season_cv.csv", "analysis/sensitivity/output/season_cv.csv", c("outcome", "model_id"), c("pairs", "races", "observed_rate", "mean_prediction", "log_loss", "brier", "log_loss_minus_baseline", "brier_minus_baseline"), "exact", 1e-6),
  list("sensitivity", "sensitivity/season_cv_by_season.csv", "analysis/sensitivity/output/season_cv_by_season.csv", c("outcome", "held_out_season"), NULL, "exact", 1e-6),
  list("sensitivity", "sensitivity/condition_shifts.csv", "analysis/sensitivity/output/condition_shifts.csv", c("outcome", "scenario", "delay_group", "threshold"), NULL, "exact", 1e-6),
  list("sensitivity", "sensitivity/condition_coefficients.csv", "analysis/sensitivity/output/condition_coefficients.csv", c("outcome", "term"), NULL, "exact", 1e-5),
  list("sensitivity", "sensitivity/feature_support.csv", "analysis/sensitivity/output/feature_support.csv", c("feature", "split"), NULL, "exact", 1e-9),
  list("sensitivity", "sensitivity/extreme_predictions.csv", "analysis/sensitivity/output/extreme_predictions.csv", "battle_id", NULL, "exact", 1e-6),
  list("raw checks", "sensitivity/exclusion_reasons_by_split.csv", "analysis/sensitivity/output/exclusion_reasons_by_split.csv", "exclusion_detail", NULL, "exact", 0),
  list("raw checks", "sensitivity/missing_h3_by_split.csv", "analysis/sensitivity/output/missing_h3_by_split.csv", "h3_missing_detail", "train", "exact", 0,
       function(b) b$train != "0"),   # R counts training rows only, so a status with no training row is absent
  list("raw checks", "sensitivity/train_excluded_rates.csv", "analysis/sensitivity/output/train_excluded_rates.csv", c("group", "gap_band"), NULL, "exact", 1e-9),
  list("raw checks", "sensitivity/train_missing_outcomes.csv", "analysis/sensitivity/output/train_missing_outcomes.csv", "quantity", NULL, "exact", 1e-9),
  list("raw checks", "sensitivity/traffic_proxy.csv", "analysis/sensitivity/output/traffic_proxy.csv", "assumed_pit_loss", NULL, "exact", 1e-9),
  list("raw checks", "sensitivity/no_response_rate.csv", "analysis/sensitivity/output/no_response_rate.csv", c("scope", "cycle", "gap_band"), NULL, "exact", 1e-9),
  list("observed rates", "extensions/observed_by_gap.csv", "figures/training/observed_by_gap.csv", c("delay_group", "gap_band"), c("pairs", "completed", "successes", "mean_completed_gap_sec", "completed_races", "missing_outcome", "observed_rate", "interval_status"), "exact", 1e-9),
  list("observed rates", "extensions/observed_by_gap.csv", "figures/training/observed_by_gap.csv", c("delay_group", "gap_band"), c("p_lo", "p_hi"), "noise", 0.1),
  list("observed rates", "extensions/no_response_counts.csv", "figures/training/no_response_counts.csv", "gap_band", "no_response_count", "exact", 0),
  list("extension 1", "extensions/execution/counts.csv", "analysis/extensions/execution/output/counts.csv", "measure", NULL, "exact", 0),
  list("extension 1", "extensions/execution/observed_by_excess.csv", "analysis/extensions/execution/output/observed_by_excess.csv", c("delay_group", "excess_band"), NULL, "exact", 1e-9),
  list("extension 1", "extensions/execution/tolerance_grid.csv", "analysis/extensions/execution/output/tolerance_grid.csv", c("delay_group", "gap_sec", "extra_sec"), NULL, "exact", 1e-9),
  list("extension 1", "extensions/execution/tolerance.csv", "analysis/extensions/execution/output/tolerance.csv", c("delay_group", "gap_sec", "threshold"), NULL, "exact", 1e-9),
  list("extension 1", "extensions/execution/coefficients.csv", "analysis/extensions/execution/output/coefficients.csv", "term", NULL, "exact", 1e-9),
  list("extension 2", "extensions/defender/defender_rates.csv", "analysis/extensions/defender/results/train/defender_rates.csv", c("outcome", "level", "delay", "gap_band"), c("pairs", "completed", "missing_outcome", "successes", "completed_races", "observed_rate", "interval_status"), "exact", 1e-9),
  list("extension 2", "extensions/defender/defender_rates.csv", "analysis/extensions/defender/results/train/defender_rates.csv", c("outcome", "level", "delay", "gap_band"), c("p_lo", "p_hi"), "noise", 0.15),
  list("extension 2", "extensions/defender/matched_overlap.csv", "analysis/extensions/defender/results/train/matched_overlap.csv", c("left", "right"), NULL, "exact", 1e-9),
  list("extension 3", "extensions/tyre_choice/counts.csv", "analysis/extensions/tyre_choice/output/counts.csv", "chaser_new_compound_role", NULL, "exact", 0),
  list("extension 3", "extensions/tyre_choice/observed_by_role.csv", "analysis/extensions/tyre_choice/output/observed_by_role.csv", c("chaser_new_compound_role", "gap_band"), NULL, "exact", 1e-9),
  list("extension 3", "extensions/tyre_choice/coefficients.csv", "analysis/extensions/tyre_choice/output/coefficients.csv", "term", NULL, "exact", 1e-9),
  list("extension 3", "extensions/tyre_choice/curves.csv", "analysis/extensions/tyre_choice/output/curves.csv", c("delay_group", "compound_role", "gap_sec"), NULL, "exact", 1e-9),
  list("extension 3", "extensions/tyre_choice/crossings.csv", "analysis/extensions/tyre_choice/output/crossings.csv", c("delay_group", "compound_role"), NULL, "exact", 1e-9),
  list("extension 4", "extensions/neutralisation/timing_gain.csv", "analysis/extensions/neutralisation/results/train/timing_gain.csv", c("condition", "delay"), c("pairs", "completed", "missing_gain", "races", "mean_gain_sec", "median_gain_sec", "interval_status"), "exact", 1e-9),
  list("extension 4", "extensions/neutralisation/common_lap_followup.csv", "analysis/extensions/neutralisation/results/train/common_lap_followup.csv", c("condition", "delay"), c("pairs", "completed", "missing_outcome", "successes", "completed_races", "observed_rate", "interval_status"), "exact", 1e-9),
  list("extension 4", "extensions/neutralisation/cohort_counts.csv", "analysis/extensions/neutralisation/results/train/cohort_counts.csv", c("condition", "exclusion_reason"), NULL, "exact", 0),
  list("extension 8", "extensions/car_driver/team_race.csv", "analysis/extensions/car_driver/output/team_race.csv", c("event_id", "team"), NULL, "exact", 1.5e-6),
  list("extension 8", "extensions/car_driver/driver_race.csv", "analysis/extensions/car_driver/output/driver_race.csv", c("event_id", "DriverId"), NULL, "exact", 1.5e-6),
  list("extension 8", "extensions/car_driver/pair_features.csv", "analysis/extensions/car_driver/output/pair_features.csv", "battle_id", NULL, "exact", 1.5e-6),
  list("extension 8", "extensions/car_driver/cv_scores.csv", "analysis/extensions/car_driver/output/cv_scores.csv", c("outcome", "model"), c("pairs", "races", "log_loss", "minus_final_v1"), "exact", 1.5e-6),
  list("extension 8", "extensions/car_driver/cv_scores.csv", "analysis/extensions/car_driver/output/cv_scores.csv", c("outcome", "model"), c("diff_lo", "diff_hi"), "noise", 0.005),
  list("extension 8", "extensions/car_driver/coefficients.csv", "analysis/extensions/car_driver/output/coefficients.csv", c("outcome", "model", "term"), NULL, "exact", 1e-5),
  list("extension 8", "extensions/car_driver/crossings.csv", "analysis/extensions/car_driver/output/crossings.csv", c("outcome", "scenario", "delay_group", "threshold"), NULL, "exact", 1.5e-6),
  list("extension 8", "extensions/car_driver/observed_by_band.csv", "analysis/extensions/car_driver/output/observed_by_band.csv", c("outcome", "measure", "band"), NULL, "exact", 1.5e-6),
  list("extension 8", "extensions/car_driver/context.csv", "analysis/extensions/car_driver/output/context.csv", "comparison", NULL, "exact", 1.5e-6),
  list("2024 selection", "tuning/tune_metrics.csv", "models/output/tuning/tune_metrics.csv", "model_id", NULL, "exact", 1e-9),
  list("2024 selection", "tuning/tune_differences.csv", "models/output/tuning/tune_differences.csv", "model_id", c("log_loss_minus_primary", "brier_minus_primary"), "exact", 1e-9),
  list("2024 selection", "tuning/tune_differences.csv", "models/output/tuning/tune_differences.csv", "model_id", c("ll_lo", "ll_hi", "br_lo", "br_hi"), "noise", 0.01),
  list("2024 selection", "tuning/teammate_sensitivity.csv", "models/output/tuning/teammate_sensitivity.csv", "check", NULL, "exact", 1e-9),
  list("2024 selection", "tuning/teammate_coefficients.csv", "models/output/tuning/teammate_coefficients.csv", "term", NULL, "exact", 1e-9),
  list("2024 selection", "tuning/tune_predictions.csv", "models/output/tuning/tune_predictions.csv", c("battle_id", "model_id"), "p_success", "exact", 1e-9),
  list("freeze", "frozen/predictions.csv", "data/derived/frozen/predictions.csv", c("battle_id", "model_id", "outcome"), c("split", "fitted_on", "p_success"), "exact", 1.5e-6),
  list("freeze", "frozen/window_grid.csv", "data/derived/frozen/window_grid.csv", c("model_id", "outcome", "delay_group", "gap_sec"), "p_success", "exact", 1.5e-6),
  list("freeze", "frozen/window_grid.csv", "data/derived/frozen/window_grid.csv", c("model_id", "outcome", "delay_group", "gap_sec"), c("p_lo", "p_hi"), "noise", 0.03),
  list("freeze", "frozen/crossing_intervals.csv", "data/derived/frozen/crossing_intervals.csv", c("model_id", "outcome", "delay_group", "threshold"), "crossing_gap_sec", "exact", 1e-9),
  list("freeze", "frozen/crossing_intervals.csv", "data/derived/frozen/crossing_intervals.csv", c("model_id", "outcome", "delay_group", "threshold"), c("lo_sec", "hi_sec"), "noise", 0.15),
  list("simulation", "simulation/scenario_grid.csv", "models/output/simulation/scenario_grid.csv", c("delay_group", "gap_sec", "extra_pit_sec"), c("success_rate", "mean_p"), "noise", 0.03),
  list("simulation", "simulation/season_check.csv", "models/output/simulation/season_check.csv", c("delay_group", "gap_band"), c("pairs", "observed_rate"), "exact", 1e-9)
)

run_verify <- function(checks = CHECKS) {
  rows <- rbindlist(lapply(checks, function(ch) {
    r_path <- file.path(R_OUT, ch[[2]]); py_path <- file.path(ROOT, ch[[3]])
    if (!file.exists(r_path)) return(data.table(step = ch[[1]], r_file = ch[[2]], python_file = ch[[3]], kind = ch[[6]],
                                                column = NA_character_, rows = NA_integer_, differ = NA_integer_,
                                                largest_difference = NA_real_, tolerance = ch[[7]], status = "R file missing"))
    res <- compare_tables(r_path, py_path, ch[[4]], ch[[5]], tol = ch[[7]], quiet = TRUE,
                          blank_heldout = ch[[2]] == "derived/pairs.csv",
                          py_rows = if (length(ch) >= 8) ch[[8]] else NULL)
    s <- res$summary
    s[, `:=`(step = ch[[1]], r_file = ch[[2]], python_file = ch[[3]], kind = ch[[6]], tolerance = ch[[7]])]
    s[, status := fifelse(differ == 0 & nrow(res$only_r) == 0 & nrow(res$only_py) == 0, "agrees",
                          fifelse(nrow(res$only_r) + nrow(res$only_py) > 0, "rows differ", "values differ"))]
    s[, .(step, r_file, python_file, kind, column, rows, differ, largest_difference, tolerance, status)]
  }))
  dir.create(file.path(R_OUT, "checks"), recursive = TRUE, showWarnings = FALSE)
  # D-017's documented CSV rounding exception is confined to this extension column.
  # It is reported explicitly; it does not excuse differences in any model feature.
  known_ids <- paste0("2023_13:", c("hamilton:3", "norris:3", "russell:4", "stroll:4"), ":max_verstappen:2")
  fields <- c("battle_id", "first_stopper_pitlane_excess_sec")
  a <- fread(file.path(R_DERIVED, "pairs.csv"), select = fields)
  b <- fread(file.path(ROOT, "data/derived/pairs.csv"), select = fields)
  rounding <- merge(a, b, by = "battle_id", suffixes = c(".r", ".py"))
  rounding[, delta := abs(first_stopper_pitlane_excess_sec.r - first_stopper_pitlane_excess_sec.py)]
  changed <- rounding[xor(is.na(first_stopper_pitlane_excess_sec.r), is.na(first_stopper_pitlane_excess_sec.py)) |
                        (!is.na(delta) & delta > 1e-9)]
  known_rounding_only <- all(changed$battle_id %in% known_ids) &&
    all(is.finite(changed$delta) & changed$delta >= 0.000999999 & changed$delta <= 0.001000001)
  rows[kind == "exact" & r_file == "derived/pairs.csv" &
         column == "first_stopper_pitlane_excess_sec" & status == "values differ" &
         differ <= 4 & largest_difference <= 0.001000001 & known_rounding_only,
       status := "documented rounding"]
  write_table(rows, file.path(R_OUT, "checks", "comparison.csv"))
  by_file <- rows[, .(columns = .N, agree = sum(status %in% c("agrees", "documented rounding"))), by = .(step, r_file, kind)]
  msg("verify: %d of %d table checks passed (documented rounding reported separately)", sum(by_file$agree == by_file$columns), nrow(by_file))
  print(rows[status != "agrees", .(step, r_file, column, kind, differ, rows, largest_difference = signif(largest_difference, 3), status)])
  invisible(rows)
}

if (sys.nframe() == 0) {
  result <- run_verify()
  if (any(!result$status %in% c("agrees", "documented rounding"))) quit(status = 1L)
}
