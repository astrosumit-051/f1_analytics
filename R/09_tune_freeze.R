# 09_tune_freeze.R: the 2024 model choice and the 2018-2024 refit, repeated in R.
#
# R translation of models/tune.py (issue #14, label holdout) and models/freeze.py
# (issue #19). Both steps were run once in Python and their results are fixed:
# final_v1 was chosen on 2024 by a rule written down first (DECISIONS D-010) and then
# frozen. This file repeats them only to show that the R code gives the same choice
# and the same frozen predictions (DECISIONS D-017). It changes nothing that was
# frozen and writes only under R/output/.
#
#   * Tuning reads 2024 outcomes (read_pairs(keep_tune = TRUE)); it never sees a
#     2025 or 2026 outcome, because read_pairs() blanks them as the file is read.
#   * The freeze refit uses 2018-2024 outcomes and predicts the 2025 and 2026 core
#     rows from their decision-time features only. It writes predictions and the
#     window, never a score. R/10_locked.R checks these predictions against the
#     committed data/derived/frozen/predictions.csv.

if (!exists("ROOT")) source(Find(file.exists, file.path(c(".", "..", "../.."), "R", "setup.R")))
source(file.path(ROOT, "R", "05_bootstrap.R"))

TUNE_OUT <- file.path(R_OUT, "tuning")
FROZEN_OUT <- file.path(R_OUT, "frozen")
TUNE_OUTCOME <- "success_h3"
CANDIDATES <- c(primary_era_v1 = "era", primary_pace_v1 = "recent_pace_diff_sec", primary_temp_v1 = "track_temp_c")
TUNE_ORDER <- c("baseline_gap_v1", "primary_v1", names(CANDIDATES))

scores <- function(y, p) {
  p <- pmin(pmax(p, 1e-15), 1 - 1e-15)
  c(log_loss = mean(-(y * log(p) + (1 - y) * log(1 - p))), brier = mean((p - y)^2))
}

#' Paired whole-race bootstrap of each model's score minus the reference model's.
paired_bootstrap <- function(frame, models, ref, draws = 2000, seed = 355) {
  idx <- split(seq_len(nrow(frame)), frame$event_id)     # races in sorted order, as pandas groupby
  set.seed(seed)
  picks <- replicate(draws, unlist(idx[sample.int(length(idx), length(idx), replace = TRUE)], use.names = FALSE),
                     simplify = FALSE)
  y <- as.numeric(frame[[TUNE_OUTCOME]])
  lapply(setNames(models, models), function(m) t(vapply(picks, function(i)
    scores(y[i], frame[[m]][i]) - scores(y[i], frame[[ref]][i]), numeric(2))))
}

#' Step 6a: the 2024 selection rule (models/tune.py docstring).
run_tuning <- function(pairs = read_pairs(keep_tune = TRUE)) {
  dir.create(TUNE_OUT, recursive = TRUE, showWarnings = FALSE)
  pairs <- pairs[split %in% c("train", "tune")]                       # never test or transfer
  core <- pairs[in_core == 1]
  train <- core[split == "train"]; tune <- core[split == "tune"]
  scored <- copy(tune[!is.na(get(TUNE_OUTCOME))])
  y <- as.numeric(scored[[TUNE_OUTCOME]])
  specs <- SPECS; fits <- list(); preds <- list()
  metric_row <- function(m) {
    s <- scores(y, scored[[m]])
    data.table(model_id = m, scored_pairs = nrow(scored), scored_races = uniqueN(scored$event_id),
               missing_outcome = sum(is.na(tune[[TUNE_OUTCOME]])), log_loss = s[["log_loss"]], brier = s[["brier"]],
               mean_prediction = mean(scored[[m]]), observed_rate = mean(y))
  }
  add_model <- function(m) {
    fits[[m]] <<- fit_model(specs[[m]], train, TUNE_OUTCOME)
    stopifnot(fits[[m]]$converged)
    set(scored, j = m, value = predict_model(fits[[m]], scored))
    preds[[m]] <<- data.table(battle_id = tune$battle_id, model_id = m, outcome = TUNE_OUTCOME, fitted_on = "train",
                              split = "tune", p_success = np_round(predict_model(fits[[m]], tune), 6))
  }
  for (m in TUNE_ORDER) add_model(m)
  metrics <- rbindlist(lapply(TUNE_ORDER, metric_row))
  p_ll <- metrics[model_id == "primary_v1", log_loss]; p_br <- metrics[model_id == "primary_v1", brier]
  qualifying <- names(CANDIDATES)[vapply(names(CANDIDATES), function(m)
    metrics[model_id == m, log_loss] < p_ll && metrics[model_id == m, brier] < p_br, logical(1))]
  chosen <- "primary_v1"
  if (length(qualifying) == 1) chosen <- qualifying
  if (length(qualifying) > 1) {
    terms <- CANDIDATES[qualifying]
    specs$primary_combined_v1 <- spec("primary_combined_v1", c(PRIMARY_FEATURES, setdiff(terms, "era")),
                                      delay_terms = TRUE, era = "era" %in% terms, random_intercept = TRUE)
    add_model("primary_combined_v1")
    metrics <- rbind(metrics, metric_row("primary_combined_v1"))
    best_single <- qualifying[which.min(metrics[match(qualifying, model_id), log_loss])]
    chosen <- if (metrics[model_id == "primary_combined_v1", log_loss] < metrics[model_id == best_single, log_loss])
      "primary_combined_v1" else best_single
  }
  final <- if (metrics[model_id == chosen, log_loss] < metrics[model_id == "baseline_gap_v1", log_loss]) chosen else "baseline_gap_v1"
  boot <- paired_bootstrap(scored, metrics$model_id, "primary_v1")
  diffs <- rbindlist(lapply(metrics$model_id, function(m) {
    d <- boot[[m]]
    data.table(model_id = m, log_loss_minus_primary = metrics[model_id == m, log_loss] - p_ll,
               ll_lo = q025(d[, 1]), ll_hi = q975(d[, 1]), brier_minus_primary = metrics[model_id == m, brier] - p_br,
               br_lo = q025(d[, 2]), br_hi = q975(d[, 2]))
  }))
  # Teammate sensitivity: primary_v1 refitted with training teammate pairs.
  tm <- pairs[clean_window == 1 & teammates == 1 & delay >= 1 & delay <= 3 & gap_before_sec > 0 & gap_before_sec <= 6]
  tm_train <- tm[split == "train"]; tm_tune <- tm[split == "tune" & !is.na(get(TUNE_OUTCOME))]
  with_tm <- fit_model(SPECS$primary_v1, rbind(train, tm_train), TUNE_OUTCOME)
  s_tm <- scores(y, predict_model(with_tm, scored))
  sens <- data.table(check = "primary_v1 fitted with training teammate pairs, scored on core tune", pairs = nrow(scored),
                     teammate_train_pairs = nrow(tm_train), log_loss = s_tm[["log_loss"]], brier = s_tm[["brier"]],
                     observed_rate = NA_real_, mean_prediction = NA_real_)
  if (nrow(tm_tune)) {
    yt <- as.numeric(tm_tune[[TUNE_OUTCOME]]); pt <- predict_model(fits$primary_v1, tm_tune); st <- scores(yt, pt)
    sens <- rbind(sens, data.table(check = "primary_v1 (core fit) scored on tune teammate pairs", pairs = nrow(tm_tune),
                                   teammate_train_pairs = nrow(tm_train), log_loss = st[["log_loss"]], brier = st[["brier"]],
                                   observed_rate = mean(yt), mean_prediction = mean(pt)))
  }
  coef <- data.table(term = names(fits$primary_v1$beta), core_only = unname(fits$primary_v1$beta),
                     with_teammates = unname(with_tm$beta))
  coef <- rbind(coef, data.table(term = "race_sd", core_only = fits$primary_v1$sigma, with_teammates = with_tm$sigma))
  r5 <- function(d) d[, (names(d)) := lapply(.SD, function(v) if (is.numeric(v)) np_round(v, 5) else v)]
  write_table(rbindlist(preds), file.path(TUNE_OUT, "tune_predictions.csv"))
  write_table(r5(copy(metrics)), file.path(TUNE_OUT, "tune_metrics.csv"))
  write_table(r5(diffs), file.path(TUNE_OUT, "tune_differences.csv"))
  write_table(r5(sens), file.path(TUNE_OUT, "teammate_sensitivity.csv"))
  write_table(coef[, `:=`(core_only = np_round(core_only, 4), with_teammates = np_round(with_teammates, 4))],
              file.path(TUNE_OUT, "teammate_coefficients.csv"))
  selection <- list(qualifying_terms = unname(CANDIDATES[qualifying]), chosen_primary = chosen, final_model = final,
                    outcome = TUNE_OUTCOME, tune_pairs = nrow(scored), tune_races = uniqueN(scored$event_id))
  writeLines(jsonlite_like(selection), file.path(TUNE_OUT, "selection.json"))
  msg("2024 selection in R: qualifying terms %s; final model %s, which %s the same terms as final_v1",
      paste(selection$qualifying_terms, collapse = " and "), final,
      if (identical(sort(specs[[final]]$numeric), sort(SPECS$final_v1$numeric))) "has" else "does NOT have")
  invisible(list(metrics = metrics, differences = diffs, selection = selection))
}

#' A small JSON writer for flat lists (no extra package needed).
jsonlite_like <- function(x) {
  val <- function(v) if (is.character(v)) {
    if (length(v) == 1) sprintf('"%s"', v) else sprintf("[%s]", paste(sprintf('"%s"', v), collapse = ", "))
  } else as.character(v)
  paste0("{\n", paste(sprintf('  "%s": %s', names(x), vapply(x, val, "")), collapse = ",\n"), "\n}")
}

#' First drop below `thr` on the 0.1-6.0 s grid; NA if none or below at the start (freeze.py).
freeze_crossing <- function(p, thr, gaps = GAPS) {
  below <- which(p < thr)
  if (!length(below) || below[1] == 1) return(NA_real_)
  i <- below[1]
  gaps[i - 1] + (thr - p[i - 1]) * (gaps[i] - gaps[i - 1]) / (p[i] - p[i - 1])
}

#' Step 6b: refit on 2018-2024 and predict every core row (models/freeze.py).
run_freeze <- function(pairs = read_pairs(keep_tune = TRUE), models = c("baseline_gap_v1", "final_v1"),
                       draws = 1000, seed = 355) {
  dir.create(FROZEN_OUT, recursive = TRUE, showWarnings = FALSE)
  core <- pairs[in_core == 1]
  fit_rows <- core[split %in% c("train", "tune")]
  locked <- core[split %in% c("test", "transfer")]
  stopifnot(all(vapply(intersect(OUTCOME_COLS, names(locked)), function(c) all(is.na(locked[[c]])), TRUE)))
  target <- rbind(fit_rows, locked)
  train_only <- fit_rows[split == "train"]
  profiles <- lapply(c(d1 = "d1", d23 = "d23"), function(g) grid_profile(train_only, GAPS, g))
  races <- split(fit_rows, by = "event_id")
  preds <- list(); grids <- list(); cross <- list(); fails <- list()
  for (mi in seq_along(models)) for (oi in seq_along(GRID_OUTCOMES)) {
    model_id <- models[mi]; oc <- GRID_OUTCOMES[oi]
    m <- fit_model(SPECS[[model_id]], fit_rows, oc)
    stopifnot(m$converged)
    preds[[length(preds) + 1]] <- data.table(battle_id = target$battle_id, model_id = model_id, outcome = oc,
      fitted_on = "train+tune", split = target$split, p_success = np_round(predict_model(m, target), 6))
    point <- lapply(profiles, function(prof) predict_model(m, prof))
    picks <- race_draws(unique(fit_rows$event_id), draws, seed + 10 * mi + oi)
    runs <- par_lapply(seq_len(nrow(picks)), function(d) {
      b <- tryCatch(fit_model(SPECS[[model_id]], resample_races(races, picks[d, ]), oc), error = function(e) e)
      if (inherits(b, "error") || !b$converged)
        return(data.table(model_id = model_id, outcome = oc, draw = d,
                          reason = if (inherits(b, "error")) conditionMessage(b) else "did not converge"))
      lapply(profiles, function(prof) predict_model(b, prof))
    })
    bad <- vapply(runs, is.data.table, logical(1))
    fails <- c(fails, runs[bad])
    ok <- runs[!bad]
    for (g in names(profiles)) {
      D <- do.call(rbind, lapply(ok, `[[`, g))
      grids[[length(grids) + 1]] <- data.table(model_id = model_id, outcome = oc, delay_group = g, gap_sec = GAPS,
        p_success = np_round(point[[g]], 6), p_lo = np_round(apply(D, 2, q025), 6), p_hi = np_round(apply(D, 2, q975), 6))
      for (thr in c(0.5, 0.25)) {
        cs <- apply(D, 1, freeze_crossing, thr = thr); okc <- cs[!is.na(cs)]
        cross[[length(cross) + 1]] <- data.table(model_id = model_id, outcome = oc, delay_group = g, threshold = thr,
          crossing_gap_sec = freeze_crossing(point[[g]], thr), lo_sec = q025(okc), hi_sec = q975(okc),
          draws_with_crossing = length(okc), draws = nrow(D))
      }
    }
    msg("freeze refit %s / %s: %d pairs, %d races; %d of %d draws failed", model_id, oc, m$n, m$races, sum(bad), draws)
  }
  cross <- rbindlist(cross)
  cross[, `:=`(crossing_gap_sec = np_round(crossing_gap_sec, 4), lo_sec = np_round(lo_sec, 4), hi_sec = np_round(hi_sec, 4))]
  write_table(rbindlist(preds), file.path(FROZEN_OUT, "predictions.csv"))
  write_table(rbindlist(grids), file.path(FROZEN_OUT, "window_grid.csv"))
  write_table(cross, file.path(FROZEN_OUT, "crossing_intervals.csv"))
  write_table(if (length(fails)) rbindlist(fails) else data.table(model_id = character(), outcome = character(),
              draw = integer(), reason = character()), file.path(FROZEN_OUT, "fitting_failures.csv"))
  print(cross[model_id == "final_v1"])
  invisible(list(predictions = rbindlist(preds), crossings = cross))
}

if (sys.nframe() == 0) {
  args <- commandArgs(trailingOnly = TRUE)
  pairs <- read_pairs(keep_tune = TRUE)
  run_tuning(pairs)
  run_freeze(pairs, draws = if (length(args)) as.integer(args[1]) else 1000)
}
