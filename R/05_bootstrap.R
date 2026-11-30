# 05_bootstrap.R: whole-race bootstrap intervals for the training window.
#
# R translation of evaluation/bootstrap.py (issue #13). Each draw samples the 2018-
# 2023 training races with replacement, refits every model on the sampled races
# (a race drawn twice counts as two races), and records:
#   * the window on the supported gap grid, with the plain-pair profile taken from
#     the sampled races;
#   * the 50% and 25% crossings;
#   * log loss and Brier score on the races left out of the draw (out-of-bag).
# The intervals are the 2.5% and 97.5% points over draws.
#
# Random draws: by default R's own generator with seed 355, so the intervals agree
# with the Python ones up to resampling noise. To check the code exactly, pass the
# Python run's race draws (R/tools/python_draws.py writes them): the intervals then
# match the committed ones.

if (!exists("ROOT")) source(Find(file.exists, file.path(c(".", "..", "../.."), "R", "setup.R")))
source(file.path(ROOT, "R", "04_window.R"))

log_loss <- function(y, p) { p <- pmin(pmax(p, 1e-15), 1 - 1e-15); -mean(y * log(p) + (1 - y) * log1p(-p)) }
brier <- function(y, p) mean((p - y)^2)
q025 <- function(x) if (length(x)) unname(quantile(x, 0.025, type = 7)) else NA_real_
q975 <- function(x) if (length(x)) unname(quantile(x, 0.975, type = 7)) else NA_real_

#' Race draws: a matrix with one row per draw and one column per sampled race.
race_draws <- function(race_ids, resamples, seed = 355, draws_file = NULL) {
  if (!is.null(draws_file)) {
    d <- fread(draws_file)
    return(do.call(rbind, split(d$event_id, d$draw))[seq_len(resamples), , drop = FALSE])
  }
  set.seed(seed)
  t(replicate(resamples, sample(race_ids, length(race_ids), replace = TRUE)))
}

#' One bootstrap sample: the races in `picked`, each copy renamed so that a race drawn
#' twice counts as two races with their own random intercepts.
resample_races <- function(races, picked) {
  rbindlist(lapply(seq_along(picked), function(i) {
    copy(races[[picked[i]]])[, `:=`(event_id = paste0("bootstrap_draw_", i),
                                   battle_id = paste0("bootstrap_draw_", i, ":", battle_id))]
  }))
}

#' Run the bootstrap for one outcome and a set of models.
bootstrap_window <- function(pairs = read_pairs(), outcome = "success_common_h3",
                             models = c("baseline_gap_v1", "final_v1"), resamples = 1000,
                             seed = 355, draws_file = NULL, drop_draws = integer(0),
                             out_dir = file.path(R_OUT, "training_runs", sub("success_", "", outcome))) {
  core <- training_core(pairs)
  core <- core[!is.na(core[[outcome]])]
  grid <- supported_grid(core)
  point <- run_training_window(pairs, outcome, models)
  races <- split(core, by = "event_id")
  draws <- race_draws(sort(names(races)), resamples, seed, draws_file)
  keep <- setdiff(seq_len(nrow(draws)), drop_draws)        # (the exact check drops draws Python could not fit)
  runs <- par_lapply(keep, function(b) {
    picked <- draws[b, ]
    training <- resample_races(races, picked)
    oob <- core[!(event_id %in% picked)]
    if (length(unique(training[[outcome]])) < 2) return(list(failure = data.table(draw = b, reason = "one_outcome_class")))
    result <- tryCatch({
      lapply(models, function(id) {
        m <- fit_model(SPECS[[id]], training, outcome)
        if (!m$converged) stop(id, " did not converge")
        list(window = window_curve(m, training, grid)[, `:=`(model_id = id, draw = b)],
             oob = if (nrow(oob)) {
               p <- np_round(predict_model(m, oob), 6)
               data.table(draw = b, model_id = id, brier = brier(oob[[outcome]], p),
                          log_loss = log_loss(oob[[outcome]], p), oob_pairs = nrow(oob))
             })
      })
    }, error = function(e) e)
    if (inherits(result, "error")) return(list(failure = data.table(draw = b, reason = conditionMessage(result))))
    list(window = rbindlist(lapply(result, `[[`, "window")), oob = rbindlist(lapply(result, `[[`, "oob")))
  })
  windows <- lapply(runs, `[[`, "window"); oob_scores <- lapply(runs, `[[`, "oob")
  failures <- lapply(runs, `[[`, "failure")
  windows <- rbindlist(windows); oob_scores <- rbindlist(oob_scores)
  failures <- rbindlist(failures)
  summarise_bootstrap(point, windows, oob_scores, failures, outcome, length(keep), out_dir)
}

#' Pointwise bands, crossing intervals and out-of-bag ranges from the draws.
summarise_bootstrap <- function(point, windows, oob_scores, failures, outcome, n_draws, dir) {
  bands <- windows[, .(p_lo = q025(p_success), p_hi = q975(p_success)), by = .(model_id, delay_group, gap_sec)]
  window <- merge(point$window, bands, by = c("model_id", "delay_group", "gap_sec"), sort = FALSE)
  setcolorder(window, c("delay_group", "gap_sec", "model_id", "outcome", "p_success", "p_lo", "p_hi"))
  per_draw <- windows[, .(threshold = THRESHOLDS,
                          gap = vapply(THRESHOLDS, function(t) crossing(gap_sec, p_success, t), numeric(1))),
                      by = .(model_id, delay_group, draw)]
  intervals <- per_draw[, .(conditional_gap_lo_sec = q025(gap[is.finite(gap)]),
                            conditional_gap_hi_sec = q975(gap[is.finite(gap)]),
                            draws_with_crossing = sum(is.finite(gap)), draws = .N),
                        by = .(model_id, delay_group, threshold)]
  crossings <- merge(point$crossings[, !"outcome"], intervals, by = c("model_id", "delay_group", "threshold"))
  ranges <- if (nrow(oob_scores)) rbindlist(lapply(c("brier", "log_loss"), function(metric)
    oob_scores[, .(metric = metric, median_oob = median(get(metric)), p_lo = q025(get(metric)),
                   p_hi = q975(get(metric)), draws = .N), by = model_id])) else data.table()
  dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  write_table(window, file.path(dir, "window_grid.csv"))
  write_table(crossings, file.path(dir, "crossing_intervals.csv"))
  write_table(ranges, file.path(dir, "out_of_bag_intervals.csv"))
  write_table(if (nrow(failures)) failures else data.table(draw = integer(0), reason = character(0)),
              file.path(dir, "fitting_failures.csv"))
  msg("%s: %d draws, %d failed", outcome, n_draws, nrow(failures))
  print(crossings[model_id == "final_v1"])
  invisible(list(window = window, crossings = crossings, ranges = ranges, failures = failures))
}

#' The window grid that the Shiny app in demo/ reads: both outcomes' bootstrap grids in
#' one file, with the provenance record (run.json) the app checks before it draws a
#' curve. Training seasons only, like the grids it combines.
write_app_window <- function(dir = file.path(R_OUT, "app")) {
  grids <- rbindlist(lapply(c("common_h3", "h3"), function(oc)
    fread(file.path(R_OUT, "training_runs", oc, "window_grid.csv"))))
  setcolorder(grids, c("model_id", "outcome", "delay_group", "gap_sec", "p_success", "p_lo", "p_hi"))
  setorderv(grids, c("model_id", "outcome", "delay_group", "gap_sec"), c(-1L, 1L, 1L, 1L))   # final model first, the app's default
  dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  path <- file.path(dir, "window_grid.csv")
  write_table(grids, path)
  jsonlite::write_json(list(
    evidence = "2018-2023 training races; whole-race bootstrap refits in R",
    split = "train", outcomes = unique(grids$outcome), models = unique(grids$model_id),
    interval_type = "pointwise 95% percentile range over 1,000 whole-race bootstrap refits",
    entry_point = c("Rscript", "R/05_bootstrap.R"), r_version = R.version.string,
    window_grid_md5 = unname(tools::md5sum(path))),
    file.path(dir, "run.json"), auto_unbox = TRUE, pretty = TRUE)
  msg("app window grid: %d rows in %s", nrow(grids), path)
  invisible(grids)
}

if (sys.nframe() == 0) {
  args <- commandArgs(trailingOnly = TRUE)
  draws_dir <- if (length(args)) args[1] else NULL   # optional folder of Python race draws
  pairs <- read_pairs()
  for (oc in c("success_common_h3", "success_h3")) {
    f <- if (!is.null(draws_dir)) file.path(draws_dir, paste0("draws_", sub("success_", "", oc), ".csv"))
    bootstrap_window(pairs, oc, draws_file = f)
  }
  if (is.null(draws_dir)) write_app_window()
}
