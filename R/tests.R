# tests.R: every check of the R code (issue #85).
#
#     Rscript R/tests.R                  # the fast checks: committed files only, about a minute
#     Rscript R/tests.R verify           # every R result table against the committed Python one
#     Rscript R/tests.R exact-bootstrap  # the R bootstrap on the Python run's own draws (slow)
#
# The fast checks are the audit checks (validity), the Pit Wall data, the What-if model
# and the dashboard's three tabs. They read only committed files: no raw data, no
# held-out outcome. "verify" needs a full run of R/analysis.R first; R/analysis.R runs it
# as its last step. "exact-bootstrap" needs `python R/tools/python_draws.py` first.
#
# Until #85 these were R/compare.R, R/verify.R, R/test_validity.R,
# R/tools/exact_bootstrap_check.R, R/pitwall/test_pitwall.R, R/explorer/test_explorer.R
# and R/dashboard/test_dashboard.R; each is a section below, with its checks unchanged.

if (!exists("run_pairs")) source(Find(file.exists, file.path(c(".", "..", "../.."), "R", "analysis.R")))
suppressPackageStartupMessages(library(shiny))

# ======================================================================================
# Comparing an R table with the Python one
# (until #85 this was R/compare.R)
# ======================================================================================

# compare.R: check an R output table against the committed Python one, cell by cell.
#
# Prints, per column, how many cells disagree. It never prints a cell value, so it
# is safe to use on tables that hold held-out outcome columns: a count of
# disagreements between two copies of a table says nothing about the outcomes.


#' Compare two CSV files row by row on `key` (one or more columns).
#'
#' Numbers agree when they differ by at most `tol`; text must match exactly; NA
#' matches only NA. Returns a data.table with one row per column: the number of
#' rows compared and the number that disagree. `columns` limits the check.
#' With `blank_heldout = TRUE` the outcome columns of 2024-2026 rows are blanked in
#' both tables first, so the check never touches a held-out outcome. `py_rows`, a
#' function of the Python table, keeps only the rows it returns TRUE for (used where
#' the R table covers the training seasons only).
compare_tables <- function(r_path, py_path, key, columns = NULL, tol = 1e-6, label = basename(r_path),
                           blank_heldout = FALSE, quiet = FALSE, py_rows = NULL) {
  a <- fread(r_path, colClasses = "character", na.strings = c("NA", ""), encoding = "UTF-8")
  b <- fread(py_path, colClasses = "character", na.strings = c("NA", ""), encoding = "UTF-8")
  if (!is.null(py_rows)) b <- b[py_rows(b)]
  required <- unique(c(key, if (is.null(columns)) union(names(a), names(b)) else columns))
  absent <- union(setdiff(required, names(a)), setdiff(required, names(b)))
  if (length(absent)) stop("Missing comparison columns: ", paste(absent, collapse = ", "))
  if (blank_heldout) for (tab in list(a, b)) for (col in intersect(OUTCOME_COLS, names(tab)))
    set(tab, which(tab$split != "train"), col, NA_character_)
  # Write-out differences that are not differences: "1" vs "1.0" in a key, TRUE vs True.
  canon <- function(x) {
    n <- suppressWarnings(as.numeric(x))
    if (all(is.na(n) == is.na(x))) return(as.character(n))
    if (all(toupper(x[!is.na(x)]) %in% c("TRUE", "FALSE"))) return(toupper(x))
    x
  }
  for (tab in list(a, b)) for (col in names(tab)) {
    v <- tab[[col]]; v[!is.na(v) & v == ""] <- NA   # an empty text cell is a missing value
    set(tab, j = col, value = canon(v))
  }
  if (anyDuplicated(a, by = key) || anyDuplicated(b, by = key)) stop("key ", paste(key, collapse = "+"), " is not unique")
  cols <- setdiff(intersect(names(b), names(a)), key)
  if (!is.null(columns)) cols <- intersect(cols, columns)
  only_r <- fsetdiff(a[, ..key], b[, ..key])
  only_py <- fsetdiff(b[, ..key], a[, ..key])
  m <- merge(a, b, by = key, suffixes = c(".r", ".py"))
  res <- rbindlist(lapply(cols, function(col) {
    x <- m[[paste0(col, ".r")]]; y <- m[[paste0(col, ".py")]]
    xn <- suppressWarnings(as.numeric(x)); yn <- suppressWarnings(as.numeric(y))
    numeric_col <- all(is.na(x) == is.na(xn)) && all(is.na(y) == is.na(yn))
    same <- if (numeric_col) (is.na(xn) & is.na(yn)) | (!is.na(xn) & !is.na(yn) & abs(xn - yn) <= tol)
            else (is.na(x) & is.na(y)) | (!is.na(x) & !is.na(y) & x == y)
    gap <- if (numeric_col && any(!is.na(xn) & !is.na(yn))) max(abs(xn - yn), na.rm = TRUE) else NA_real_
    data.table(column = col, rows = nrow(m), differ = sum(!same), largest_difference = gap)
  }))
  if (!quiet) msg("%s: %d rows in R, %d in Python, %d matched on %s; %d only in R, %d only in Python; %d of %d columns identical",
      label, nrow(a), nrow(b), nrow(m), paste(key, collapse = "+"), nrow(only_r), nrow(only_py),
      sum(res$differ == 0), nrow(res))
  bad <- res[differ > 0]
  if (nrow(bad) && !quiet) print(bad[, .(column, rows, differ)])
  invisible(list(summary = res, only_r = only_r, only_py = only_py,
                 identical = nrow(bad) == 0 && nrow(only_r) == 0 && nrow(only_py) == 0))
}

# ======================================================================================
# Every R result table against the committed Python one
# (until #85 this was R/verify.R)
# ======================================================================================

# verify.R: check every R result table against the committed Python one.
#
#     Rscript R/tests.R verify
#
# Writes R/output/checks/comparison.csv: one row per table and column, with the
# number of rows compared, how many disagree beyond the tolerance and the largest
# difference. Two kinds of check:
#   * "exact": deterministic results (pairs, features, fits, windows, crossings, rates,
#     2024 scores, frozen predictions). R must agree to the stated tolerance.
#   * "noise": results that depend on random draws (bootstrap ranges, Monte Carlo
#     rates). R uses its own random numbers, so these agree only up to resampling
#     noise; the table records the largest difference. `Rscript R/tests.R exact-bootstrap`
#     shows that with the Python draws the bootstrap ranges agree exactly.
# Held-out outcome columns are blanked in both pairs tables before they are compared.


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

# ======================================================================================
# Audit checks: holdout blanking and the comparison itself
# (until #85 this was R/test_validity.R)
# ======================================================================================

# Audit regression checks that need no model fitting or held-out outcomes.
#
#     Rscript R/tests.R   (with the other fast checks)
test_validity <- function() local({
  n <- 0L
  check <- function(label, value) {
    stopifnot(isTRUE(value)); n <<- n + 1L; cat("PASS:", label, "\n")
  }
  a <- tempfile(fileext = ".csv"); b <- tempfile(fileext = ".csv")
  writeLines(c("battle_id,event_id,year,split,success_h3", "train,2018_01,2018,train,1",
               "protected,2025_01,2025,test,DO_NOT_CONVERT"), a)
  p <- read_pairs(a)
  check("protected sentinel is blanked", is.na(p$success_h3[2]))
  writeLines(c("battle_id,event_id,year,split,success_h3", "bad,2025_01,2025,train,1"), a)
  check("mislabelling a protected year as training fails", inherits(try(read_pairs(a), silent = TRUE), "try-error"))
  writeLines(c("id,value", "a,1"), a); writeLines(c("id,other", "a,1"), b)
  check("missing comparison column fails", inherits(try(compare_tables(a, b, "id", quiet = TRUE), silent = TRUE), "try-error"))
  writeLines(c("id,value", "a,2"), b)
  check("numeric drift fails comparison", !compare_tables(a, b, "id", quiet = TRUE)$identical)
  writeLines(c("id,value", "a,1", "b,1"), b)
  check("extra rows fail comparison", !compare_tables(a, b, "id", quiet = TRUE)$identical)
  unlink(c(a, b))
  if (file.exists(SCHEMA))
    check("the schema copy in analysis.R equals contracts/schema.csv",
          identical(SCHEMA_COPY, readChar(SCHEMA, file.size(SCHEMA), useBytes = TRUE)))
  cat(sprintf("ALL %d VALIDITY CHECKS PASSED\n", n))
})

# ======================================================================================
# The R bootstrap on the Python draws
# (until #85 this was R/tools/exact_bootstrap_check.R)
# ======================================================================================

# exact_bootstrap_check.R: run the R bootstrap on the Python run's own race draws.
#
#     python R/tools/python_draws.py        # writes R/output/python_draws/
#     Rscript R/tests.R exact-bootstrap
#
# With the same draws, the R intervals should equal the committed Python ones in
# evaluation/training_runs/. Draws that the Python run could not fit (listed in its
# fitting_failures.csv) are left out here too. Writes to R/output/checks/exact_bootstrap/
# and prints the comparison. A verification aid only: R/analysis.R uses R's own draws.
exact_bootstrap_check <- function() {
  pairs <- read_pairs()
  for (oc in c("common_h3", "h3")) {
    py <- file.path(ROOT, "evaluation", "training_runs", oc)
    failed <- fread(file.path(py, "fitting_failures.csv"))
    out <- file.path(R_OUT, "checks", "exact_bootstrap", oc)
    bootstrap_window(pairs, paste0("success_", oc), draws_file = file.path(R_OUT, "python_draws", paste0("draws_", oc, ".csv")),
                     drop_draws = if (nrow(failed)) failed$draw else integer(0), out_dir = out)
    compare_tables(file.path(out, "window_grid.csv"), file.path(py, "window_grid.csv"),
                   c("model_id", "delay_group", "gap_sec"), c("p_success", "p_lo", "p_hi"), tol = 2e-6)
    compare_tables(file.path(out, "crossing_intervals.csv"), file.path(py, "crossing_intervals.csv"),
                   c("model_id", "delay_group", "threshold"), tol = 1e-6)
    compare_tables(file.path(out, "out_of_bag_intervals.csv"), file.path(py, "out_of_bag_intervals.csv"),
                   c("model_id", "metric"), tol = 1e-6)
  }
}

# ======================================================================================
# Loading the dashboard for its checks
# ======================================================================================

#' The dashboard (R/dashboard/app.R) loaded into an environment, as Shiny would load it.
load_app <- function() {
  app <- new.env(parent = globalenv())
  local({ owd <- setwd(file.path(ROOT, "R", "dashboard")); on.exit(setwd(owd)); sys.source("app.R", envir = app) })
  app
}

#' Run a block of checks with the app's objects in reach (and the app itself as `app`).
in_app <- function(app, expr) {
  e <- new.env(parent = app); e$app <- app
  eval(substitute(expr), e)
}
html_of <- function(x) paste(unlist(x), collapse = " ")

# ======================================================================================
# The Pit Wall data
# (until #85 this was R/pitwall/test_pitwall.R)
# ======================================================================================

# test_pitwall.R: checks for the Pit Wall data (issues #68, #82).
#
#   Rscript R/tests.R   (with the other fast checks)
#
# Uses only committed files (no raw data, no model fit), so it runs in a second.
# It checks that the chances in the demo are the frozen model's, that the decision-lap
# inputs are the pairs table's, and that the data are plain CSV files written by R.
# The Shiny tab itself is checked by test_dashboard() below.
test_pitwall <- function(app = load_app()) in_app(app, {
  passed <- 0L
  check <- function(ok, what) {
    if (!isTRUE(ok)) stop("FAILED: ", what, call. = FALSE)
    passed <<- passed + 1L
    cat("ok  ", what, "\n")
  }

  check(setequal(list.files(PITWALL_DATA_DIR), c("battles.csv", "laps.csv", "meta.csv", "results_2025.csv")),
        "data folder holds the four CSV files and nothing else (no JSON)")
  pw <- read_pitwall()
  B <- pw$battles; L <- pw$laps; meta <- pw$meta
  pairs <- read_pairs()   # 2025 outcomes blanked: only ids and features are compared
  core25 <- pairs[in_core == 1 & year == 2025]
  frozen <- fread(file.path(R_OUT, "frozen", "predictions.csv"))[model_id == "final_v1" & outcome == "success_h3"]
  ids <- B$battle_id

  check(setequal(ids, core25$battle_id) && !anyDuplicated(ids), "one battle per 2025 core pair (130)")
  check(meta$model == "final_v1" && meta$outcome == "success_h3", "frozen final_v1, primary outcome")
  check(setequal(unique(L$battle_id), ids) && !anyDuplicated(L[, .(battle_id, lap)]), "every battle has its laps, one row per lap")
  check(identical(B$battle_id, B[order(round, ref_lap)]$battle_id), "battle list ordered by race and decision lap (never by result)")

  ref <- L[B[, .(battle_id, ref_lap)], on = .(battle_id, lap = ref_lap)]
  mine <- ifelse(B$delay == 1, ref$p_d1, ref$p_d23)
  want <- frozen$p_success[match(ids, frozen$battle_id)]
  check(max(abs(mine - want)) < 1e-6, "decision-lap chance equals R/output/frozen/predictions.csv (actual rival response)")
  check(all(abs(B$frozen_p - want) < 1e-9), "stored frozen_p equals the frozen file")

  # Decision-lap inputs equal the pairs table's features.
  p <- core25[match(ids, battle_id)]
  same <- function(a, b) all((is.na(a) & is.na(b)) | abs(a - b) < 1e-3)
  check(same(ref$gap, p$gap_before_sec), "gap at the decision lap = gap_before_sec")
  for (f in c("tyre_age_diff", "cars_between_at_ref", "rejoin_traffic_cars", "recent_pace_diff_sec", "track_temp_c"))
    check(same(ref[[f]], p[[f]]), sprintf("%s at the decision lap = pairs.csv", f))

  # The blend is a weighted mean of the two rival responses, with the training share.
  w <- meta$share_d1
  sc <- L[!is.na(p)]
  check(all(c(sc$p, sc$p_d1, sc$p_d23) >= 0 & c(sc$p, sc$p_d1, sc$p_d23) <= 1), "every chance is between 0 and 1")
  check(max(abs(sc$p - (w * sc$p_d1 + (1 - w) * sc$p_d23))) < 2e-6, "main chance = training-share blend of the two responses")
  check(w > 0.4 && w < 0.7, "share of one-lap responses is plausible")

  # Chances only where the model applies: before the stop, 0 < gap <= 6 s.
  sc <- sc[B, on = "battle_id", nomatch = 0]
  check(all(sc$lap <= sc$ref_lap & sc$gap > 0 & sc$gap <= 6), "no chance after the decision lap or outside the 0-6 s gap range")
  last <- L[, .(last = max(lap)), by = battle_id][B, on = "battle_id"]
  check(all(last$last <= last$comparison_lap + 3), "replay stops at the 3-lap horizon")
  check(all(!is.na(ref$p)), "every battle has a chance at its decision lap")
  check(all(L[B, on = "battle_id"][, decision == (lap <= ref_lap)]), "inputs stored for the decision laps only")

  # The Reveal file: one row per battle, ids only matched (no rate is computed here).
  res_ids <- fread(file.path(PITWALL_DATA_DIR, "results_2025.csv"), select = "battle_id", colClasses = "character")$battle_id
  check(setequal(res_ids, ids) && !anyDuplicated(res_ids), "results_2025.csv has one row per battle")

  # Support table behind the "read this chance as rough" note (issue #76).
  sup <- support_table(pairs)
  check(sup$pairs == nrow(pairs[in_core == 1 & year <= 2024]) && sup$max_cars_near_gap[sup$gap_grid == 0.5] == 1,
        "support table built from the 2018-2024 fitting pairs; at most 1 car between near a 0.5 s gap")
  lv <- L[battle_id == "2025_22:hamilton:29:hulkenberg:30" & lap == 28]
  tn <- trust_note(lv, sup)
  check(abs(lv$p - 0.82) < 0.005 && identical(tn$level, "rough") && grepl("track temperature", tn$text),
        "featured Las Vegas lap 28: 82%, rough note for the cold track")

  cat(sprintf("\n%d checks passed\n", passed))
})

# ======================================================================================
# The What-if model and tab
# (until #85 this was R/explorer/test_explorer.R)
# ======================================================================================

# test_explorer.R: checks for the undercut explorer. Run from the repository root:
#   Rscript R/tests.R   (with the other fast checks)
test_explorer <- function(app = load_app()) in_app(app, {
  suppressPackageStartupMessages(library(shiny))

  ok <- 0L
  check <- function(what, cond) {
    if (!isTRUE(cond)) stop("FAIL: ", what, call. = FALSE)
    ok <<- ok + 1L
    cat("PASS:", what, "\n")
  }

  pairs <- read_pairs()
  ex <- build_explorer(pairs)

  # 1. Only training outcomes reach the app.
  for (oc in names(EXPLORER_OUTCOMES)) {
    check(paste("fitted on training races only,", oc),
          all(ex[[oc]]$models$final_v1$n == nrow(explorer_rows(pairs, oc))) &&
            all(pairs[split != "train", is.na(get(oc))]))
  }

  # 2. With every input at the plain pair, the app gives the report's window.
  grid <- fread(file.path(ROOT, "R", "output", "app", "window_grid.csv"))
  for (oc in names(EXPLORER_OUTCOMES)) for (id in c("final_v1", "baseline_gap_v1")) for (g in c("d1", "d23")) {
    ours <- scenario_curve(ex, oc, id, g)
    theirs <- grid[model_id == id & outcome == oc & delay_group == g]
    check(sprintf("plain-pair curve matches window_grid.csv (%s, %s, %s)", id, oc, g),
          nrow(theirs) == nrow(ours) && max(abs(theirs$p_success - ours$p)) < 5e-6)
  }
  cross <- lapply(c(d1 = "d1", d23 = "d23"), function(g) attr(scenario_curve(ex, "success_common_h3", "final_v1", g), "crossings"))
  check("50% and 25% points are 0.85/1.87 s (1 lap) and 1.28/2.63 s (2-3 laps)",
        all(abs(round(c(cross$d1, cross$d23), 2) - c(0.85, 1.87, 1.28, 2.63)) < 1e-9))
  p1 <- scenario_point(ex, "success_common_h3", "final_v1", 1, "d23")
  check("1 s behind, rival 2-3 laps later: 57.2%", abs(p1$p - 0.571632) < 5e-6 && p1$lo < p1$p && p1$p < p1$hi)

  # 3. Directions the coefficients imply.
  at <- function(vals) scenario_point(ex, "success_common_h3", "final_v1", 1, "d1", vals)$p
  check("slower recent pace lowers the chance", at(list(recent_pace_diff_sec = 1)) < at(list(recent_pace_diff_sec = -0.5)))
  check("2-3 lap response is above 1 lap at 1 s", p1$p > scenario_point(ex, "success_common_h3", "final_v1", 1, "d1")$p)
  check("gap-only model ignores the situation", abs(
    scenario_point(ex, "success_common_h3", "baseline_gap_v1", 1, "d1", list(track_temp_c = 50))$p -
      scenario_point(ex, "success_common_h3", "baseline_gap_v1", 1, "d1")$p) < 1e-12)
  check("3 laps maps to the pooled 2-3 lap group", delay_group_of(3) == "d23" && delay_group_of(2) == "d23" && delay_group_of(1) == "d1")

  check("primary outcome never overlays different follow-up clocks",
        identical(comparison_groups("success_h3", "d23"), "d23") &&
          identical(comparison_groups("success_common_h3", "d1"), c("d1", "d23")))
  near <- observed_near(ex, "success_h3", 3, "d1")
  manual <- training_core(pairs)[delay_group == "d1" & abs(gap_before_sec - 3) <= 0.5]
  check("nearby counts include missing outcomes and races", near$total == nrow(manual) &&
        near$n + near$missing == near$total && near$missing == sum(is.na(manual$success_h3)) &&
        near$races == uniqueN(manual[!is.na(success_h3)]$event_id))
  amb <- data.table(gap_sec = 1:4, p = c(.6, .4, .6, .4))
  attr(amb, "crossings") <- c(p50 = NA_real_)
  attr(amb, "crossing_status") <- c(p50 = "multiple_downward_crossings")
  check("multiple crossings are labelled ambiguous", grepl("ambiguous", crossing_description(amb, "p50")))

  # 3b. Guards from the train-only model checks (issue #76).
  check("cars between is not a control and is held at none",
        !"cars_between_at_ref" %in% FEATURES$column &&
        all(vapply(names(EXPLORER_OUTCOMES), function(oc) ex[[oc]]$plain$cars_between_at_ref == 0, logical(1))))
  check("five inputs are marked weak evidence, pace is not",
        setequal(FEATURES[evidence == "weak", column], c("tyre_age_diff", "rejoin_traffic_cars", "circuit_pitlane_median_sec",
                                                           "overtaking_difficulty", "track_temp_c")))
  corner <- list(tyre_age_diff = -10, circuit_pitlane_median_sec = 20, rejoin_traffic_cars = 0,
                 overtaking_difficulty = 0, recent_pace_diff_sec = -1, track_temp_c = 23)
  nn_corner <- nearest_pair(ex, "success_common_h3", "final_v1", 0.2, corner)
  nn_plain <- nearest_pair(ex, "success_common_h3", "final_v1", 1, list())
  check("all-favourable corner is flagged as unlike any past cycle, the plain pair is not",
        nn_corner$distance > nn_corner$limit && nn_plain$distance < nn_plain$limit)

  # 4. The What-if tab of the dashboard (R/dashboard/app.R) reacts to the controls.
  testServer(app$server, {
    plain <- setNames(lapply(FEATURES$column, app$slider_plain), FEATURES$column)
    do.call(session$setInputs, c(list(gap = 1, response = "2", model = "final_v1", outcome = "success_common_h3",
                                      acc_outcome = "success_h3", acc_season = "test"), plain))
    check("server: 1 s, rival 2-3 laps later gives 57.2%", abs(wi$point()$p - 0.571632) < 5e-6)
    check("server: plain pair recognised, report range shown", wi$is_plain() && grepl("39%", html_of(output$hero)))
    session$setInputs(recent_pace_diff_sec = 0.8)
    check("server: moving pace changes the chance", wi$point()$p < 0.5716 && !wi$is_plain())
    session$setInputs(gap = 0.15, response = "1")
    check("server: extrapolation warning below the 1-lap support", grepl("extrapolation", html_of(output$hero)))
    own_plain <- setNames(lapply(FEATURES$column, function(col) app$slider_plain(col, "success_h3")), FEATURES$column)
    do.call(session$setInputs, c(list(gap = 1, response = "1", outcome = "success_h3"), own_plain))
    check("server: switching outcome uses its own exact plain profile", wi$is_plain() &&
          abs(wi$values()$recent_pace_diff_sec - ex$success_h3$plain$recent_pace_diff_sec) < 1e-12 &&
          abs(wi$point()$p - scenario_point(ex, "success_h3", "final_v1", 1, "d1")$p) < 1e-10)
    check("server: primary view has one curve and says why", length(wi$curves()) == 1 && grepl("only the chosen response", html_of(output$curve_head)))
    check("server: primary curve renders", length(output$curve) > 0)
    check("server: missing outcomes and interval caveat are visible",
          grepl("missing of", html_of(output$hero)) && grepl("race SD fixed", html_of(output$hero)))
    do.call(session$setInputs, c(list(gap = 1, response = "1", outcome = "success_common_h3"), plain))
    check("server: plain pair shows no unsupported warning", !grepl("no data behind it|unlike any past", html_of(output$hero)))
    check("server: no cars-between control", is.null(input$cars_between_at_ref))
    do.call(session$setInputs, c(list(gap = 0.2, response = "2"), corner))
    check("server: all-favourable corner is flagged", grepl("unlike any past pit cycle", html_of(output$hero)))
    check("server: model explanation renders without a formatting error", grepl("estimation uncertainty", html_of(output$about)))
  })

  cat(sprintf("ALL %d EXPLORER CHECKS PASSED\n", ok))
})

# ======================================================================================
# The dashboard: Pit Wall and Accuracy tabs
# (until #85 this was R/dashboard/test_dashboard.R)
# ======================================================================================

# test_dashboard.R: checks for the dashboard's Pit Wall and Accuracy tabs (issues #79, #82).
# The What-if tab is checked by test_explorer(); the Pit Wall data files by
# test_pitwall().
#
#   Rscript R/tests.R   (with the other fast checks)
#
# Reads only committed files. The Accuracy checks compare the screen with the saved
# locked scores; nothing is scored here.
test_dashboard <- function(app = load_app()) in_app(app, {
  suppressPackageStartupMessages(library(shiny))

  ok <- 0L
  check <- function(what, cond) {
    if (!isTRUE(cond)) stop("FAIL: ", what, call. = FALSE)
    ok <<- ok + 1L
    cat("PASS:", what, "\n")
  }

  ui <- html_of(as.character(app$ui))

  # 1. One app, three tabs; the old explorer command starts the same app.
  check("three tabs: Pit Wall, What-if, Accuracy",
        all(vapply(c('data-value="pitwall"', 'data-value="whatif"', 'data-value="accuracy"'), grepl, TRUE, x = ui, fixed = TRUE)))
  r_files <- list.files(file.path(ROOT, "R"), pattern = "\\.(R|Rmd)$", recursive = TRUE)
  check("all the R code is in five files (#85)",
        setequal(r_files, c("analysis.R", "tests.R", "undercut_window_analysis.Rmd", "dashboard/app.R", "dashboard/visuals.R")))

  # 2. The Pit Wall tab is plain Shiny on R-written CSV files: no iframe, no HTML page, no JSON.
  code_lines <- unlist(lapply(file.path(ROOT, "R", c("dashboard/app.R", "dashboard/visuals.R")), readLines))
  code <- paste(code_lines[!grepl("^\\s*#", code_lines)], collapse = "\n")   # code only, not comments
  check("no iframe, no JSON and no standalone page behind the dashboard",
        !grepl("iframe", ui) && !grepl("json", code, ignore.case = TRUE) &&
          !length(list.files(file.path(ROOT, "R"), pattern = "\\.json$", recursive = TRUE, full.names = TRUE)[
            grepl("R/(dashboard|pitwall|explorer)/", list.files(file.path(ROOT, "R"), pattern = "\\.json$", recursive = TRUE, full.names = TRUE))]))
  check("Pit Wall battle list is ordered by race and lap, not by result",
        identical(app$PW$battles$battle_id, app$PW$battles[order(round, ref_lap)]$battle_id) && !"success" %in% names(app$PW$battles))
  check("Pit Wall reads results_2025.csv only in the Reveal card, for one battle",
        length(gregexpr("pitwall_result(", code, fixed = TRUE)[[1]]) == 1 &&
          grepl("if (revealed() && k == last) pw_result_card(b, row_of(b$ref_lap), pitwall_result(b$battle_id))", code, fixed = TRUE))

  # 3. Accuracy reads only the saved locked results and the training summaries.
  paths <- unlist(app$accuracy_paths(ROOT))
  check("Accuracy reads only saved result files (no pairs table, no model fit)",
        all(file.exists(paths)) && !any(grepl("pairs.csv|derived", paths)) &&
          all(grepl("locked_results/(test|transfer)/|R/output/(locked|coverage|models|tuning|sensitivity)/", paths)))
  scores <- fread(file.path(ROOT, "R", "output", "locked", "heldout_scores.csv"))
  fin <- function(oc, sp) scores[model_id == "final_v1" & outcome == oc & split == sp]
  check("locked 2025 primary score is the reported one (23.4% predicted, 16.7% happened, 114 pairs)",
        abs(fin("success_h3", "test")$mean_prediction - 0.234) < 5e-4 && abs(fin("success_h3", "test")$observed_rate - 1 / 6) < 1e-9 &&
          fin("success_h3", "test")$scored_pairs == 114)

  testServer(app$server, {
    # Pit Wall: the featured Las Vegas battle, before and after Reveal.
    lv <- "2025_22:hamilton:29:hulkenberg:30"
    session$flushReact()                       # the start-up observer picks the first battle
    check("Pit Wall opens on the first battle", pw$bid() == app$PW$battles$battle_id[1])
    pw$choose(lv); session$flushReact()
    b <- app$PW$battles[battle_id == lv]
    check("Pit Wall starts a few laps before the call, with no result shown",
          pw$lap() == b$ref_lap - 6 && !grepl("What happened", html_of(output$pw_call)))
    pw$set_lap(b$ref_lap); session$flushReact()
    call <- html_of(output$pw_call)
    check("decision lap shows the frozen chance (82%, box now), the rival split and the rough note",
          grepl(">82%<", call, fixed = TRUE) && grepl("BOX NOW", call) && grepl("Rough estimate", call) && grepl("Real call", call))
    check("feature tiles render without cars between (D-023), and the lap chart renders",
          grepl("Pace, last 3 laps", html_of(output$pw_feats)) && !grepl("Cars between", html_of(output$pw_feats)) && length(output$pw_chart) > 0 &&
            length(output$pw_strip) > 0)
    check("the slider stops at the decision lap until Reveal", pw$lap_max() == b$ref_lap && !pw$step(1))
    pw$reveal(); session$flushReact()
    check("Reveal opens the replay laps but shows the result only at the last lap",
          pw$revealed() && pw$lap_max() == b$comparison_lap + 3 && !grepl("What happened", html_of(output$pw_call)))
    pw$stop_play(); pw$set_lap(pw$lap_max()); session$flushReact()
    check("at the last replay lap the battle's own result is shown", grepl("What happened", html_of(output$pw_call)) &&
            grepl("The model said <b>82%</b>", html_of(output$pw_call), fixed = TRUE))
    pw$choose(app$PW$battles$battle_id[1]); session$flushReact()
    check("choosing another battle hides the result again", !pw$revealed() && !grepl("What happened", html_of(output$pw_call)))

    session$setInputs(acc_outcome = "success_h3", acc_season = "test", gap = 1, response = "1",
                      model = "final_v1", outcome = "success_common_h3")
    t25 <- html_of(output$acc_test); t26 <- html_of(output$acc_transfer)
    check("2025 tile shows the saved predicted and observed rates",
          grepl("23.4%", t25, fixed = TRUE) && grepl("16.7%", t25, fixed = TRUE) && grepl("114 pairs", t25, fixed = TRUE))
    x <- fin("success_h3", "transfer")
    check("2026 tile shows the saved rates", grepl(app$pct1(x$mean_prediction), t26, fixed = TRUE) &&
          grepl(app$pct1(x$observed_rate), t26, fixed = TRUE))
    cmp <- html_of(output$acc_compare); b <- scores[model_id == "baseline_gap_v1" & outcome == "success_h3" & split == "test"]
    check("comparison shows the saved log loss for both models and says it is within noise",
          grepl(sprintf("%.3f", fin("success_h3", "test")$log_loss), cmp) && grepl(sprintf("%.3f", b$log_loss), cmp) &&
            grepl("within noise", cmp))
    check("calibration chart and timeline render", length(output$acc_calibration) > 0 && grepl("Frozen", html_of(output$acc_timeline)))
    session$setInputs(acc_outcome = "success_common_h3", acc_season = "transfer")
    y <- fin("success_common_h3", "test")
    check("switching outcome switches every tile to the saved common-lap scores",
          grepl(app$pct1(y$mean_prediction), html_of(output$acc_test), fixed = TRUE) &&
            grepl("2026, same", html_of(output$acc_compare)))
    check("calibration groups come from the saved file", nrow(app$ACC$calibration[model_id == "final_v1" & outcome == "success_common_h3" & split == "transfer"]) > 0 &&
            length(output$acc_bins) > 0)
  })

  cat(sprintf("ALL %d DASHBOARD CHECKS PASSED\n", ok))
})

# ======================================================================================
# The run
# ======================================================================================

if (sys.nframe() == 0) {
  mode <- commandArgs(trailingOnly = TRUE)[1]
  if (is.na(mode)) {
    test_validity()
    app <- load_app()
    test_pitwall(app); test_explorer(app); test_dashboard(app)
    cat("\nEVERY CHECK PASSED\n")
  } else if (mode == "verify") {
    if (!HAVE_PYTHON) stop("verify compares R with the Python reference copies, which are only in the repository")
    result <- run_verify()
    if (any(!result$status %in% c("agrees", "documented rounding"))) quit(status = 1L)
  } else if (mode == "exact-bootstrap") {
    exact_bootstrap_check()
  } else stop("usage: Rscript R/tests.R [verify | exact-bootstrap]")
}
