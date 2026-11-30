# 06_sensitivity.R: training-season sensitivity checks behind the report.
#
# R translation of analysis/sensitivity/window_checks.py. Outcomes are read for the
# 2018-2023 training seasons only. Rows from 2024-2026 are used for feature ranges and
# for the frozen predictions, both known at the end of ref_lap; read_pairs() has
# already blanked their outcome columns. Nothing here refits, rescores or changes the
# frozen models or the locked results.
#
# Writes to R/output/sensitivity/:
#   averaged_window.csv, averaged_crossings.csv: the final_v1 window at the training
#     medians (the report's curve) and averaged over the real training pairs of each
#     delay group, with whole-race bootstrap ranges;
#   horizon_window.csv, horizon_crossings.csv, horizon_rates.csv: final_v1 refitted on
#     the 0, 3 and 5-lap outcomes over the same training pairs;
#   season_cv.csv, season_cv_by_season.csv: leave-one-season-out log loss and Brier;
#   condition_shifts.csv, condition_coefficients.csv: how the crossings move when one
#     decision-time feature changes;
#   feature_support.csv, extreme_predictions.csv: training feature ranges, held-out
#     pairs outside them, and the most confident frozen predictions (features only).
#
# Bootstrap ranges use R's random numbers (seed 355), so they agree with the Python
# ones up to resampling noise; every point estimate agrees exactly.

if (!exists("ROOT")) source(Find(file.exists, file.path(c(".", "..", "../.."), "R", "setup.R")))
source(file.path(ROOT, "R", "05_bootstrap.R"))

SENS_OUT <- file.path(R_OUT, "sensitivity")
dir.create(SENS_OUT, recursive = TRUE, showWarnings = FALSE)
FEATURES <- c("tyre_age_diff", "circuit_pitlane_median_sec", "rejoin_traffic_cars", "cars_between_at_ref",
              "overtaking_difficulty", "recent_pace_diff_sec", "track_temp_c")
GROUPS <- c("d1", "d23")
HORIZONS <- c("success_h0", "success_h3", "success_h5")

#' Window at the median profile of the fitting rows (the report's curve) and averaged
#' over the real pairs of each delay group in `population`.
curves <- function(m, profile_rows, grid, population) {
  rbindlist(lapply(GROUPS, function(g) {
    gaps <- grid$gap_sec[grid$delay_group == g]
    med <- predict_model(m, grid_profile(profile_rows, gaps, g))
    pop <- population[population$delay_group == g]
    expanded <- pop[rep(seq_len(nrow(pop)), each = length(gaps))]
    expanded[, gap_before_sec := rep_len(gaps, nrow(expanded))]
    avg <- rowMeans(matrix(predict_model(m, expanded), nrow = length(gaps)))
    data.table(delay_group = g, gap_sec = gaps, medians = med, averaged = avg)
  }))
}

#' Crossings of both curves at 50% and 25%.
crossings_of <- function(cs) {
  rbindlist(lapply(GROUPS, function(g) {
    d <- cs[cs$delay_group == g]
    rbindlist(lapply(THRESHOLDS, function(thr) rbindlist(lapply(c("medians", "averaged"), function(curve) {
      x <- crossing_status(d$gap_sec, d[[curve]], thr)
      data.table(delay_group = g, threshold = thr, curve = curve, crossing_gap_sec = x$x, status = x$status)
    }))))
  }))
}

#' Whole-race bootstrap of final_v1: curves and crossings per successful draw.
bootstrap_curves <- function(rows, outcome, grid, population, resamples, seed, spec = "final_v1") {
  races <- split(rows, by = "event_id")
  draws <- race_draws(unique(rows$event_id), resamples, seed)
  runs <- par_lapply(seq_len(nrow(draws)), function(b) {
    sample <- resample_races(races, draws[b, ])
    m <- tryCatch(fit_model(SPECS[[spec]], sample, outcome), error = function(e) NULL)
    if (is.null(m) || !m$converged) return(NULL)
    cs <- curves(m, sample, grid, population)
    list(curves = cs[, draw := b], crossings = crossings_of(cs)[, draw := b])
  })
  ok <- Filter(Negate(is.null), runs)
  list(curves = rbindlist(lapply(ok, `[[`, "curves")), crossings = rbindlist(lapply(ok, `[[`, "crossings")),
       failed = length(runs) - length(ok))
}

summarise_crossings <- function(point, draws, failed, resamples, labels) {
  rbindlist(lapply(seq_len(nrow(point)), function(i) {
    r <- point[i]
    ok <- draws[delay_group == r$delay_group & threshold == r$threshold & curve == r$curve & !is.na(crossing_gap_sec),
                crossing_gap_sec]
    cbind(as.data.table(labels), data.table(delay_group = r$delay_group, threshold = r$threshold, curve = r$curve,
          crossing_gap_sec = r$crossing_gap_sec, lo_sec = q025(ok), hi_sec = q975(ok), draws_with_crossing = length(ok),
          successful_draws = resamples - failed, failed_draws = failed))
  }))
}

averaged_window <- function(train, resamples, seed) {
  grids <- list(); crosses <- list()
  for (outcome in c("success_common_h3", "success_h3")) {
    rows <- train[!is.na(train[[outcome]])]
    grid <- supported_grid(rows)
    m <- fit_model(SPECS$final_v1, rows, outcome)
    point <- curves(m, rows, grid, train)
    b <- bootstrap_curves(rows, outcome, grid, train, resamples, seed)
    band <- b$curves[, .(p_medians_lo = q025(medians), p_medians_hi = q975(medians),
                         p_averaged_lo = q025(averaged), p_averaged_hi = q975(averaged)), by = .(delay_group, gap_sec)]
    w <- merge(point[, .(outcome = outcome, delay_group, gap_sec, p_medians = medians, p_averaged = averaged)],
               band, by = c("delay_group", "gap_sec"), sort = FALSE)
    grids[[outcome]] <- w[, .(outcome, delay_group, gap_sec, p_medians, p_medians_lo, p_medians_hi,
                              p_averaged, p_averaged_lo, p_averaged_hi)]
    crosses[[outcome]] <- summarise_crossings(crossings_of(point), b$crossings, b$failed, resamples,
                                              list(outcome = outcome, pairs = nrow(rows), races = uniqueN(rows$event_id)))
    msg("averaged window, %s: %d draws, %d failed", outcome, resamples, b$failed)
  }
  list(window = rbindlist(grids), crossings = rbindlist(crosses))
}

horizon <- function(train, resamples, seed) {
  rows <- train[complete.cases(train[, ..HORIZONS])]
  grid <- supported_grid(rows)
  windows <- list(); crosses <- list()
  for (outcome in HORIZONS) {
    m <- fit_model(SPECS$final_v1, rows, outcome)
    point <- curves(m, rows, grid, rows)
    b <- bootstrap_curves(rows, outcome, grid, rows, resamples, seed)
    windows[[outcome]] <- point[, .(outcome = outcome, delay_group, gap_sec, p_medians = medians)]
    x <- summarise_crossings(crossings_of(point), b$crossings, b$failed, resamples,
                             list(outcome = outcome, pairs = nrow(rows), races = uniqueN(rows$event_id)))
    crosses[[length(crosses) + 1]] <- x[curve == "medians"]
    # Each outcome on all of its own complete rows, point estimate only.
    own <- train[!is.na(train[[outcome]])]
    mo <- fit_model(SPECS$final_v1, own, outcome)
    xo <- crossings_of(curves(mo, own, supported_grid(own), own))[curve == "medians"]
    crosses[[length(crosses) + 1]] <- xo[, `:=`(outcome = outcome, curve = "medians_own_rows", pairs = nrow(own),
                                               races = uniqueN(own$event_id))]
    msg("horizon, %s: %d draws, %d failed", outcome, resamples, b$failed)
  }
  rate_row <- function(scope, d) data.table(scope = scope, pairs = nrow(d), races = uniqueN(d$event_id),
    rate_success_h0 = mean(d$success_h0), rate_success_h3 = mean(d$success_h3), rate_success_h5 = mean(d$success_h5))
  rates <- rbind(rate_row("all", rows), rate_row("d1", rows[delay_group == "d1"]), rate_row("d23", rows[delay_group == "d23"]))
  h3_known <- train[!is.na(success_h3) & !is.na(success_h0)]
  ahead0 <- h3_known[success_h0 == 1]
  ahead3 <- rows[success_h3 == 1]
  holding <- data.table(scope = c("held_h3_given_h0", "held_h5_given_h3"), pairs = c(nrow(ahead0), nrow(ahead3)),
                        held = c(sum(ahead0$success_h3), sum(ahead3$success_h5)),
                        share = c(mean(ahead0$success_h3), mean(ahead3$success_h5)),
                        sample = c("h0 and h3 known", "h0, h3 and h5 known"))
  complete <- data.table(scope = paste0("complete_", HORIZONS),
                         pairs = vapply(HORIZONS, function(o) sum(!is.na(train[[o]])), integer(1)))
  list(window = rbindlist(windows), crossings = rbindlist(crosses, fill = TRUE),
       rates = rbindlist(list(rates, holding, complete), fill = TRUE))
}

log_loss_vec <- function(y, q) { q <- pmin(pmax(q, 1e-15), 1 - 1e-15); mean(-(y * log(q) + (1 - y) * log(1 - q))) }

season_cv <- function(train, resamples, seed) {
  specs <- SPECS
  specs$gap_delay_plain_v1 <- spec("gap_delay_plain_v1", delay_terms = TRUE)
  specs$gap_delay_v1 <- spec("gap_delay_v1", delay_terms = TRUE, random_intercept = TRUE)
  models <- c("baseline_gap_v1", "gap_delay_plain_v1", "gap_delay_v1", "primary_v1", "final_v1")
  pooled <- list(); by_season <- list()
  for (outcome in c("success_h3", "success_common_h3")) {
    d <- copy(train[!is.na(train[[outcome]])])
    for (mid in models) {
      q <- rep(NA_real_, nrow(d))
      for (yr in sort(unique(d$year))) {
        test <- d$year == yr
        q[test] <- predict_model(fit_model(specs[[mid]], d[!test], outcome), d[test])
      }
      set(d, j = mid, value = q)
    }
    y <- as.numeric(d[[outcome]])
    uniq <- sort(unique(d$event_id))
    idx <- split(seq_len(nrow(d)), d$event_id)[uniq]
    rd <- race_draws(uniq, resamples, seed)
    draws <- lapply(seq_len(nrow(rd)), function(b) unlist(idx[rd[b, ]], use.names = FALSE))
    base <- d$baseline_gap_v1
    base_ll <- log_loss_vec(y, base); base_br <- mean((base - y)^2)
    for (mid in models) {
      q <- d[[mid]]
      diff <- vapply(draws, function(i) log_loss_vec(y[i], q[i]) - log_loss_vec(y[i], base[i]), numeric(1))
      ll <- log_loss_vec(y, q); br <- mean((q - y)^2)
      pooled[[length(pooled) + 1]] <- data.table(outcome = outcome, model_id = mid, pairs = nrow(d), races = length(uniq),
        observed_rate = mean(y), mean_prediction = mean(q), log_loss = ll, brier = br,
        log_loss_minus_baseline = ll - base_ll, brier_minus_baseline = br - base_br,
        diff_lo = q025(diff), diff_hi = q975(diff), resamples = resamples, seed = seed)
    }
    for (yr in sort(unique(d$year))) {
      g <- d[year == yr]
      yy <- as.numeric(g[[outcome]])
      by_season[[length(by_season) + 1]] <- cbind(
        data.table(outcome = outcome, held_out_season = yr, pairs = nrow(g), races = uniqueN(g$event_id)),
        as.data.table(lapply(setNames(models, models), function(mid) log_loss_vec(yy, g[[mid]]))))
    }
  }
  list(pooled = rbindlist(pooled), by_season = rbindlist(by_season))
}

#' Crossings at the median profile when one decision-time feature is moved.
condition_shifts <- function(train) {
  sdv <- vapply(FEATURES, function(c) sd(as.numeric(train[[c]]), na.rm = TRUE), numeric(1))
  known <- train[!is.na(success_common_h3)]
  med <- vapply(FEATURES, function(c) median(as.numeric(known[[c]]), na.rm = TRUE), numeric(1))
  scenarios <- list(
    list("training medians", NA, NA),
    list("one car between", "cars_between_at_ref", 1), list("two cars between", "cars_between_at_ref", 2),
    list("chaser 0.5 s/lap slower", "recent_pace_diff_sec", med[["recent_pace_diff_sec"]] + 0.5),
    list("chaser 0.5 s/lap faster", "recent_pace_diff_sec", med[["recent_pace_diff_sec"]] - 0.5),
    list("chaser tyres 5 laps older", "tyre_age_diff", 5), list("chaser tyres 5 laps younger", "tyre_age_diff", -5),
    list("track 10 C hotter", "track_temp_c", med[["track_temp_c"]] + 10),
    list("track 10 C cooler", "track_temp_c", med[["track_temp_c"]] - 10),
    list("one projected rejoin car", "rejoin_traffic_cars", 1),
    list("pit lane 3 s longer", "circuit_pitlane_median_sec", med[["circuit_pitlane_median_sec"]] + 3),
    list("overtaking 1 SD harder", "overtaking_difficulty", med[["overtaking_difficulty"]] + sdv[["overtaking_difficulty"]]))
  rows <- list(); coefs <- list()
  for (outcome in c("success_common_h3", "success_h3")) {
    fit_rows <- train[!is.na(train[[outcome]])]
    m <- fit_model(SPECS$final_v1, fit_rows, outcome)
    cf <- model_coefficients(m)[, outcome := outcome]
    cf[, z := estimate / std_error]
    coefs[[outcome]] <- cf
    grid <- supported_grid(fit_rows)
    for (s in scenarios) for (g in GROUPS) {
      gaps <- grid$gap_sec[grid$delay_group == g]
      prof <- grid_profile(fit_rows, gaps, g)
      if (!is.na(s[[2]])) set(prof, j = s[[2]], value = s[[3]])
      p <- predict_model(m, prof)
      at2 <- approx(gaps, p, xout = 2.0, rule = 2)$y          # numpy interp holds the end values
      for (thr in THRESHOLDS) {
        x <- crossing_status(gaps, p, thr)
        rows[[length(rows) + 1]] <- data.table(outcome = outcome, scenario = s[[1]],
          feature = if (is.na(s[[2]])) "" else s[[2]], value = if (is.na(s[[2]])) NA_real_ else s[[3]],
          delay_group = g, threshold = thr, crossing_gap_sec = x$x, status = x$status, p_at_2s = at2)
      }
    }
  }
  # As in the Python, the feature summaries are joined on the raw feature name, which
  # no model term carries (terms end in _z), so these two columns stay empty.
  sds <- data.table(term = FEATURES, training_sd = unname(sdv), training_median = unname(med))
  coefs <- merge(rbindlist(coefs), sds, by = "term", all.x = TRUE, sort = FALSE)
  list(shifts = rbindlist(rows), coefficients = coefs)
}

#' Training feature ranges and how many held-out pairs fall outside them (features only).
feature_support <- function(pairs, train) {
  held <- pairs[in_core == 1 & split != "train"]
  rbindlist(lapply(FEATURES, function(c) {
    t <- as.numeric(train[[c]])
    lo <- min(t, na.rm = TRUE); hi <- max(t, na.rm = TRUE); mu <- mean(t, na.rm = TRUE); s <- sd(t, na.rm = TRUE)
    q <- unname(quantile(t, c(0.25, 0.5, 0.75), na.rm = TRUE, type = 7))
    rbindlist(lapply(c("tune", "test", "transfer"), function(sp) {
      v <- as.numeric(held[split == sp][[c]]); v <- v[!is.na(v)]
      data.table(feature = c, train_min = lo, train_max = hi, train_mean = mu, train_sd = s, train_q25 = q[1],
                 train_median = q[2], train_q75 = q[3], split = sp, core_pairs = length(v),
                 outside_train_range = sum(v < lo | v > hi),
                 max_abs_z = if (length(v)) max(abs(v - mu) / s) else NA_real_)
    }))
  }))
}

#' The most confident frozen final_v1 predictions per held-out season (no outcomes).
extreme_predictions <- function(pairs, train, frozen) {
  held <- pairs[in_core == 1 & split != "train"]
  pred <- frozen[model_id == "final_v1" & outcome == "success_h3" & split %in% c("test", "transfer")]
  top <- pred[order(-p_success)][, head(.SD, 2), by = split]
  out <- merge(top, held[, c("battle_id", "gap_before_sec", "delay_group", FEATURES), with = FALSE],
               by = "battle_id", all.x = TRUE, sort = FALSE)
  for (c in FEATURES) {
    t <- as.numeric(train[[c]])
    set(out, j = paste0(c, "_z"), value = (out[[c]] - mean(t, na.rm = TRUE)) / sd(t, na.rm = TRUE))
  }
  out
}

run_sensitivity <- function(pairs = read_pairs(), resamples = 1000, seed = 355) {
  train <- training_core(pairs)
  stopifnot(nrow(train) > 0, all(train$year >= 2018 & train$year <= 2023))
  aw <- averaged_window(train, resamples, seed)
  write_table(aw$window, file.path(SENS_OUT, "averaged_window.csv"))
  write_table(aw$crossings, file.path(SENS_OUT, "averaged_crossings.csv"))
  h <- horizon(train, resamples, seed)
  write_table(h$window, file.path(SENS_OUT, "horizon_window.csv"))
  write_table(h$crossings, file.path(SENS_OUT, "horizon_crossings.csv"))
  write_table(h$rates, file.path(SENS_OUT, "horizon_rates.csv"))
  cv <- season_cv(train, 2000, seed)
  write_table(cv$pooled, file.path(SENS_OUT, "season_cv.csv"))
  write_table(cv$by_season, file.path(SENS_OUT, "season_cv_by_season.csv"))
  cs <- condition_shifts(train)
  write_table(cs$shifts, file.path(SENS_OUT, "condition_shifts.csv"))
  write_table(cs$coefficients, file.path(SENS_OUT, "condition_coefficients.csv"))
  write_table(feature_support(pairs, train), file.path(SENS_OUT, "feature_support.csv"))
  frozen <- fread(file.path(ROOT, "data", "derived", "frozen", "predictions.csv"),
                  colClasses = list(character = "battle_id"))
  write_table(extreme_predictions(pairs, train, frozen), file.path(SENS_OUT, "extreme_predictions.csv"))
  print(aw$crossings[, .(outcome, delay_group, threshold, curve, crossing_gap_sec = round(crossing_gap_sec, 2),
                         lo_sec = round(lo_sec, 2), hi_sec = round(hi_sec, 2))])
  invisible(list(averaged = aw, horizon = h, season_cv = cv, shifts = cs))
}

if (sys.nframe() == 0) {
  args <- commandArgs(trailingOnly = TRUE)
  run_sensitivity(resamples = if (length(args)) as.integer(args[1]) else 1000)
}
