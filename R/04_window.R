# 04_window.R: fit the models on the 2018-2023 training races and draw the window.
#
# R translation of models/build_outputs.py (issue #11) and of the point estimates in
# evaluation/bootstrap.py and evaluation/evaluate.py (issues #12, #13):
#   * coefficients and fit summaries for the gap-only, primary and final models, for
#     the primary outcome (success_h3) and the common-lap outcome (success_common_h3);
#   * predictions for the core rows of the training and 2024 seasons (a prediction
#     needs no outcome, so this reads no 2024 outcome);
#   * the window: the predicted chance on a 0.1 s gap grid, for a pair with every
#     other feature at its training median (the "plain pair"), and the gaps at which
#     it falls below 50% and 25%;
#   * a cross-check of the final model against lme4::glmer.

if (!exists("ROOT")) source(Find(file.exists, file.path(c(".", "..", "../.."), "R", "setup.R")))
source(file.path(ROOT, "R", "03_model.R"))

MODEL_OUT <- file.path(R_OUT, "models")
dir.create(MODEL_OUT, recursive = TRUE, showWarnings = FALSE)
GRID_OUTCOMES <- c("success_h3", "success_common_h3")
GAPS <- round((1:60) / 10, 1)
THRESHOLDS <- c(0.50, 0.25)
FEATURE_MEDIANS <- c("tyre_age_diff", "circuit_pitlane_median_sec", "rejoin_traffic_cars",
                     "cars_between_at_ref", "overtaking_difficulty", "recent_pace_diff_sec", "track_temp_c",
                     "chaser_tyre_age", "leader_tyre_age", "overtaking_imputed")

#' Training core rows (2018-2023, in_core = 1). Outcomes of other seasons are never loaded.
training_core <- function(pairs = read_pairs()) pairs[in_core == 1 & split == "train"]

#' Grid rows for one delay group, every other feature at its median over `rows`
#' (the era at its most common value).
grid_profile <- function(rows, gaps, group) {
  prof <- data.table(gap_before_sec = gaps, delay_group = group)
  for (col in FEATURE_MEDIANS) prof[[col]] <- median(as.numeric(rows[[col]]), na.rm = TRUE)
  era_counts <- table(rows$era)
  prof$era <- names(era_counts)[which.max(era_counts)]
  prof
}

#' The gap grid inside the gaps observed for each delay group among `rows`
#' (evaluation/bootstrap.py make_grid).
supported_grid <- function(rows) {
  rbindlist(lapply(c("d1", "d23"), function(g) {
    gaps <- rows$gap_before_sec[rows$delay_group == g]
    data.table(delay_group = g, gap_sec = GAPS[GAPS >= min(gaps) & GAPS <= max(gaps)])
  }))
}

#' Predicted window on a grid, for a fitted model and the rows that set the profile.
window_curve <- function(m, profile_rows, grid) {
  rbindlist(lapply(split(grid, by = "delay_group"), function(g) {
    prof <- grid_profile(profile_rows, g$gap_sec, g$delay_group[1])
    g[, p_success := np_round(predict_model(m, prof), 6)]
  }))
}

#' The single downward crossing of `threshold`, by linear interpolation between grid
#' points, and why there is none when there is none (evaluation/evaluate.py crossing).
crossing_status <- function(gaps, p, threshold) {
  if (length(gaps) < 2) return(list(x = NA_real_, status = "insufficient_grid"))
  if (all(p == threshold)) return(list(x = NA_real_, status = "flat_at_threshold"))
  hits <- c()
  for (i in seq_len(length(gaps) - 1)) {
    left <- p[i]; right <- p[i + 1]
    if (left >= threshold && threshold > right)
      hits <- c(hits, gaps[i] + (left - threshold) / (left - right) * (gaps[i + 1] - gaps[i]))
  }
  n <- length(p)
  if (p[n] == threshold && p[n - 1] > threshold) hits <- c(hits, gaps[n])
  if (length(hits) == 1) return(list(x = hits, status = "crossed"))
  list(x = NA_real_, status = if (length(hits)) "multiple_downward_crossings" else "no_downward_crossing")
}

#' The crossing alone; NA when the curve never crosses or crosses more than once.
crossing <- function(gaps, p, threshold) crossing_status(gaps, p, threshold)$x

#' Crossings of 50% and 25% for each delay group of a window table.
window_crossings <- function(window) {
  window[, .(threshold = THRESHOLDS,
             crossing_gap_sec = vapply(THRESHOLDS, function(t) crossing(gap_sec, p_success, t), numeric(1))),
         by = .(model_id, outcome, delay_group)]
}

#' Step 4a: fits on the training races (models/build_outputs.py).
run_training_fits <- function(pairs = read_pairs(), models = c("baseline_gap_v1", "primary_v1", "final_v1")) {
  train <- training_core(pairs)
  target <- pairs[in_core == 1 & split %in% c("train", "tune")]
  preds <- list(); grids <- list(); coefs <- list(); summary <- list()
  for (id in models) for (oc in GRID_OUTCOMES) {
    m <- fit_model(SPECS[[id]], train, oc)
    preds[[length(preds) + 1]] <- data.table(battle_id = target$battle_id, model_id = id, outcome = oc,
                                             fitted_on = "train", split = target$split,
                                             p_success = np_round(predict_model(m, target), 6))
    for (g in c("d1", "d23")) {
      prof <- grid_profile(train, GAPS, g)
      grids[[length(grids) + 1]] <- data.table(model_id = id, outcome = oc, delay_group = g, gap_sec = GAPS,
                                               p_success = np_round(predict_model(m, prof), 6))
    }
    coefs[[length(coefs) + 1]] <- model_coefficients(m)[, `:=`(model_id = id, outcome = oc)]
    k <- length(m$beta) + as.integer(m$spec$random_intercept)
    summary[[length(summary) + 1]] <- data.table(model_id = id, outcome = oc, fitted_on = "train",
      pairs = m$n, races = m$races, parameters = k, loglik = round(m$loglik, 3),
      aic = round(2 * k - 2 * m$loglik, 3), race_sd = round(m$sigma, 4), converged = m$converged)
  }
  out <- list(predictions = rbindlist(preds), window_grid = rbindlist(grids),
              coefficients = rbindlist(coefs), fit_summary = rbindlist(summary))
  out$coefficients[, `:=`(estimate = np_round(estimate, 6), std_error = np_round(std_error, 6))]
  for (n in names(out)) write_table(out[[n]], file.path(MODEL_OUT, paste0(n, ".csv")))
  print(out$fit_summary)
  invisible(out)
}

#' Step 4b: the training window on the supported grid, with the plain-pair profile
#' taken over the pairs that have the outcome (as in evaluation/bootstrap.py).
run_training_window <- function(pairs = read_pairs(), outcome = "success_common_h3",
                                models = c("baseline_gap_v1", "final_v1")) {
  core <- training_core(pairs)
  core <- core[!is.na(core[[outcome]])]
  grid <- supported_grid(core)
  window <- rbindlist(lapply(models, function(id) {
    m <- fit_model(SPECS[[id]], core, outcome)
    window_curve(m, core, grid)[, `:=`(model_id = id, outcome = outcome)]
  }))
  setcolorder(window, c("delay_group", "gap_sec", "model_id", "outcome", "p_success"))
  crossings <- window_crossings(window)
  dir <- file.path(R_OUT, "training_runs", sub("success_", "", outcome))
  dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  write_table(window, file.path(dir, "window_point.csv"))
  write_table(crossings, file.path(dir, "crossings_point.csv"))
  print(crossings[model_id == "final_v1"])
  invisible(list(window = window, crossings = crossings))
}

#' Step 4c: refit the final model with lme4::glmer (adaptive Gauss-Hermite quadrature,
#' 25 nodes) on the same design matrix, as an independent check of the likelihood.
run_lme4_check <- function(pairs = read_pairs(), outcome = "success_h3") {
  if (!requireNamespace("lme4", quietly = TRUE)) { msg("lme4 not installed; skipping the cross-check"); return(invisible(NULL)) }
  core <- training_core(pairs)
  core <- core[!is.na(core[[outcome]])]
  ours <- fit_model(SPECS$final_v1, core, outcome)
  X <- design_matrix(ours$design, core)
  dat <- data.frame(y = as.numeric(core[[outcome]]), race = core$event_id, X[, -1])
  form <- as.formula(paste("y ~", paste(colnames(X)[-1], collapse = " + "), "+ (1 | race)"))
  g <- lme4::glmer(form, data = dat, family = binomial, nAGQ = 25,
                   control = lme4::glmerControl(optimizer = "bobyqa", optCtrl = list(maxfun = 1e5)))
  cmp <- data.table(term = names(ours$beta), ours = unname(ours$beta), lme4 = unname(lme4::fixef(g)))
  cmp <- rbind(cmp, data.table(term = "race_sd", ours = ours$sigma, lme4 = attr(lme4::VarCorr(g)$race, "stddev")[[1]]))
  cmp[, difference := ours - lme4]
  write_table(cmp, file.path(MODEL_OUT, "lme4_check.csv"))
  msg("lme4 cross-check (%s): largest difference in a coefficient or the race SD = %.4f", outcome, max(abs(cmp$difference)))
  invisible(cmp)
}

if (sys.nframe() == 0) {
  pairs <- read_pairs()
  run_training_fits(pairs)
  for (oc in GRID_OUTCOMES) run_training_window(pairs, oc)
  run_lme4_check(pairs)
}
