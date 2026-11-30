# 07_extensions.R: observed rates by gap and the four extensions (training seasons).
#
# R translation of:
#   figures/stats.py rate_summary and figures/plot_windows.py summarize_pairs
#     (observed common-lap success by delay group and gap band, issue #12);
#   analysis/extensions/execution/analyze.py    (extension 1, pit-stop time tolerance);
#   analysis/extensions/defender/analyze.py     (extension 2, the defender's view);
#   analysis/extensions/tyre_choice/analyze.py  (extension 3, tyre choice at the stop);
#   analysis/extensions/neutralisation/analyze.py (extension 4, safety cars).
#
# Every outcome read here is from 2018-2023. Rows from other seasons are only counted
# (execution and tyre-choice counts by split), which the holdout rules allow.
# Intervals resample whole races with multinomial weights; they use R's random numbers
# (seed 355), so they agree with the Python ones up to resampling noise. Point values
# agree exactly.

if (!exists("ROOT")) source(Find(file.exists, file.path(c(".", "..", "../.."), "R", "setup.R")))
source(file.path(ROOT, "R", "03_model.R"))

EXT_OUT <- file.path(R_OUT, "extensions")
GAP_EDGES <- 0:6
GAP_LABELS <- paste0(GAP_EDGES[-7], "–", GAP_EDGES[-1])

gap_bands <- function(gaps) cut(gaps, GAP_EDGES, labels = GAP_LABELS, right = TRUE)

#' Training rows with a clean window, different teams and a gap up to 6 s
#' (figures/plot_windows.py eligible_training).
eligible_training <- function(pairs) {
  train <- pairs[split == "train"]
  stopifnot(nrow(train) > 0, all(train$year >= 2018 & train$year <= 2023))
  train[clean_window == 1 & teammates == 0 & gap_before_sec <= 6]
}

#' Multinomial race weights: one row per resample, one column per race (sorted).
race_weights <- function(n_races, resamples, seed) {
  set.seed(seed)
  t(rmultinom(resamples, n_races, rep(1 / n_races, n_races)))
}

#' Observed rate per group with a whole-race bootstrap interval (figures/stats.py).
rate_summary <- function(rows, groups, outcome, resamples = 400, seed = 355) {
  y <- as.numeric(rows[[outcome]])
  stopifnot(all(y[!is.na(y)] %in% c(0, 1)), !anyNA(rows$event_id))
  if (!nrow(rows)) return(data.table())
  race_ids <- sort(unique(rows$event_id))
  W <- race_weights(length(race_ids), resamples, seed)
  keys <- unique(rows[, ..groups])
  setorderv(keys, groups)
  rbindlist(lapply(seq_len(nrow(keys)), function(k) {
    group <- rows[keys[k], on = groups, nomatch = NULL]
    known <- group[!is.na(group[[outcome]])]
    s <- tapply(as.numeric(known[[outcome]]), factor(known$event_id, levels = race_ids), sum)
    n <- tapply(as.numeric(known[[outcome]]), factor(known$event_id, levels = race_ids), length)
    s[is.na(s)] <- 0; n[is.na(n)] <- 0
    den <- drop(W %*% n)
    rates <- ifelse(den > 0, drop(W %*% s) / den, NA_real_)
    supported <- rates[is.finite(rates)]
    races <- uniqueN(known$event_id)
    ok <- length(supported) > 0 && races >= 2
    cbind(keys[k], data.table(pairs = nrow(group), completed = nrow(known), missing_outcome = nrow(group) - nrow(known),
      successes = as.integer(sum(known[[outcome]])), completed_races = races,
      observed_rate = if (nrow(known)) mean(as.numeric(known[[outcome]])) else NA_real_,
      p_lo = if (ok) unname(quantile(supported, 0.025)) else NA_real_,
      p_hi = if (ok) unname(quantile(supported, 0.975)) else NA_real_,
      bootstrap_draws = resamples, draws_without_observations = sum(den == 0), seed = seed,
      interval_status = if (races >= 2) "race_percentile" else "unsupported_fewer_than_two_races",
      status = "descriptive"))
  }))
}

# ---------------------------------------------------------------- observed by gap

#' Observed common-lap success by delay group and 1 s gap band (plot_windows.py).
observed_by_gap <- function(pairs, resamples = 400, seed = 355, outcome = "success_common_h3") {
  rows <- eligible_training(pairs)
  rows <- rows[!(delay_group %in% c("d1", "d23")) | in_core == 1]
  rows[, gap_band := gap_bands(gap_before_sec)]
  y <- rows[[outcome]]
  summary <- rows[, .(pairs = .N, completed = sum(!is.na(get(outcome))), successes = sum(get(outcome), na.rm = TRUE),
                      mean_completed_gap_sec = mean(gap_before_sec[!is.na(get(outcome))]),
                      completed_races = uniqueN(event_id[!is.na(get(outcome))])),
                  by = .(delay_group, gap_band)]
  summary[completed == 0, mean_completed_gap_sec := NA_real_]
  summary[, missing_outcome := pairs - completed]
  summary[, observed_rate := ifelse(completed > 0, successes / completed, NA_real_)]
  bands <- rate_summary(rows, c("delay_group", "gap_band"), outcome, resamples, seed)
  summary <- merge(summary, bands[, .(delay_group, gap_band, p_lo, p_hi, interval_status, bootstrap_draws,
                                      draws_without_observations, seed, status)], by = c("delay_group", "gap_band"))
  summary[, evidence := "2018–2023 training races"]
  summary[]
}

#' No-response records by gap band (training rows only; counts, no rate).
no_response_counts <- function(no_response) {
  rows <- eligible_training(no_response)
  data.table(gap_band = GAP_LABELS, no_response_count = as.integer(table(gap_bands(rows$gap_before_sec))),
             rate_status = "pending_denominator")
}

# ---------------------------------------------------------------- extension 1: execution

EXCESS <- "first_stopper_pitlane_excess_sec"

#' The extra pit-lane time at which the probability first drops below `threshold`.
first_crossing <- function(extra, p, threshold) {
  below <- which(p < threshold)
  if (!length(below)) return(list(x = NA_real_, status = "not_closed_within_6s"))
  i <- below[1]
  if (i == 1) return(list(x = 0, status = "already_below"))
  list(x = round(extra[i - 1] + (threshold - p[i - 1]) * (extra[i] - extra[i - 1]) / (p[i] - p[i - 1]), 2),
       status = "crossed")
}

most_common <- function(x) { t <- table(x); names(t)[which.max(t)] }

run_execution <- function(pairs, base_model = "final_v1", outcome = "success_common_h3") {
  out <- file.path(EXT_OUT, "execution"); dir.create(out, recursive = TRUE, showWarnings = FALSE)
  core_all <- pairs[in_core == 1]
  by_split <- core_all[, .(value = sum(get(EXCESS) > 2, na.rm = TRUE)), keyby = split]
  counts <- rbind(
    data.table(measure = "core pairs", value = nrow(core_all)),
    data.table(measure = "core pairs, excess > 2 s (pipeline race median, 10-60 s stops)",
               value = sum(core_all[[EXCESS]] > 2, na.rm = TRUE)),
    data.table(measure = "coverage audit figure (race median over all matched stops)", value = 98L),
    by_split[, .(measure = paste0("core pairs, excess > 2 s, split ", split), value)])
  train <- copy(pairs[split == "train" & in_core == 1])
  set(train, j = EXCESS, value = pmin(pmax(train[[EXCESS]], -2), 10))
  base <- SPECS[[base_model]]
  sp <- base; sp$model_id <- paste0(base_model, "+excess"); sp$numeric <- c(base$numeric, EXCESS)
  m <- fit_model(sp, train, outcome)
  stopifnot(m$converged)
  obs <- train[!is.na(train[[outcome]])]
  obs[, excess_band := cut(get(EXCESS), c(-Inf, 0, 1, 2, 5, Inf), labels = c("<=0 s", "0-1 s", "1-2 s", "2-5 s", ">5 s"))]
  observed <- CJ(delay_group = sort(unique(obs$delay_group)), excess_band = levels(obs$excess_band))
  agg <- obs[, .(pairs = .N, successes = sum(get(outcome)), rate = mean(get(outcome))), by = .(delay_group, excess_band = as.character(excess_band))]
  observed <- merge(observed, agg, by = c("delay_group", "excess_band"), all.x = TRUE, sort = FALSE)
  observed[is.na(pairs), `:=`(pairs = 0L, successes = 0)]
  observed[, excess_band := factor(excess_band, levels(obs$excess_band))]
  setorder(observed, delay_group, excess_band)
  observed[, `:=`(rate = np_round(rate, 4), status = "descriptive, training seasons 2018-2023")]
  med <- sapply(setdiff(sp$numeric, EXCESS), function(c) median(as.numeric(train[[c]]), na.rm = TRUE))
  base_excess <- median(train[[EXCESS]], na.rm = TRUE)
  extra <- round((0:60) * 0.1, 1)
  gaps <- round((1:12) * 0.5, 1)
  grid <- list(); tol <- list()
  for (g in c("d1", "d23")) for (gap in gaps) {
    prof <- cbind(data.table(gap_before_sec = rep(gap, length(extra)), delay_group = g, era = most_common(train$era)),
                  as.data.table(as.list(med)))
    set(prof, j = EXCESS, value = pmin(base_excess + extra, 10))
    p <- predict_model(m, prof)
    grid[[length(grid) + 1]] <- data.table(delay_group = g, gap_sec = gap, extra_sec = extra, p_success = np_round(p, 4))
    for (thr in c(0.5, 0.25)) {
      x <- first_crossing(extra, p, thr)
      tol[[length(tol) + 1]] <- data.table(delay_group = g, gap_sec = gap, threshold = thr,
        p_at_median_stop = round(p[1], 4), extra_sec_to_close = x$x, status = x$status)
    }
  }
  coef <- model_coefficients(m)
  coef[, `:=`(estimate = np_round(estimate, 4), std_error = np_round(std_error, 4), status = "assumption-based (training fit)")]
  write_table(counts, file.path(out, "counts.csv"))
  write_table(observed, file.path(out, "observed_by_excess.csv"))
  write_table(rbindlist(grid)[, status := "assumption-based"], file.path(out, "tolerance_grid.csv"))
  write_table(rbindlist(tol)[, status := "assumption-based"], file.path(out, "tolerance.csv"))
  write_table(coef, file.path(out, "coefficients.csv"))
  msg("extension 1 (execution): %d pairs, %d races; excess slope %.4f per SD (SD %.3f s)", m$n, m$races,
      m$beta[[paste0(EXCESS, "_z")]], m$design$scale[[EXCESS]])
  invisible(list(counts = counts, observed = observed, tolerance = rbindlist(tol), coefficients = coef))
}

# ---------------------------------------------------------------- extension 2: defender

defender_rows <- function(pairs) {
  rows <- eligible_training(pairs)
  stopifnot(all(rows$delay %in% -3:3))
  rows[, gap_band := gap_bands(gap_before_sec)]
  rows[, chaser_not_ahead_common_h0 := 1 - success_common_h0]
  rows[]
}

#' Exact observed overlap by season, gap band and integer tyre-age difference, each
#' shared stratum weighted by the smaller group's count. No causal reading.
matched_overlap <- function(rows, left = "d1", right = "same_lap") {
  sample <- rows[delay_group %in% c(left, right)]
  missing <- sum(is.na(sample$tyre_age_diff) | is.na(sample$success_common_h3))
  sample <- sample[!is.na(tyre_age_diff) & !is.na(success_common_h3)]
  strata <- sample[, .(mean = mean(success_common_h3), size = .N), by = .(year, gap_band, tyre_age_diff, delay_group)]
  wide <- dcast(strata, year + gap_band + tyre_age_diff ~ delay_group, value.var = c("mean", "size"))
  ml <- paste0("mean_", left); mr <- paste0("mean_", right)
  both <- wide[!is.na(get(ml)) & !is.na(get(mr))]
  w <- pmin(both[[paste0("size_", left)]], both[[paste0("size_", right)]])
  data.table(left = left, right = right, common_strata = nrow(both), matched_pairs_per_group = as.integer(sum(w)),
             missing_matching_or_outcome = missing,
             left_rate = if (sum(w)) weighted.mean(both[[ml]], w) else NA_real_,
             right_rate = if (sum(w)) weighted.mean(both[[mr]], w) else NA_real_,
             status = if (sum(w)) "descriptive_overlap_only" else "unsupported_no_overlap")
}

run_defender <- function(pairs, resamples = 400, seed = 355) {
  out <- file.path(EXT_OUT, "defender"); dir.create(out, recursive = TRUE, showWarnings = FALSE)
  rows <- defender_rows(pairs)
  tables <- list()
  for (oc in c("success_common_h0", "success_common_h3", "chaser_not_ahead_common_h0"))
    for (lv in list(list(c("delay"), "overall"), list(c("delay", "gap_band"), "gap_band")))
      tables[[length(tables) + 1]] <- rate_summary(rows, lv[[1]], oc, resamples, seed)[, `:=`(outcome = oc, level = lv[[2]])]
  summary <- rbindlist(tables, fill = TRUE)[, evidence := "training observations, 2018-2023"]
  overlap <- rbindlist(lapply(c("d23", "same_lap", "leader_first"), function(g) matched_overlap(rows, "d1", g)))
  write_table(summary, file.path(out, "defender_rates.csv"))
  write_table(overlap[, evidence := "training observations, 2018-2023"], file.path(out, "matched_overlap.csv"))
  invisible(list(rates = summary, overlap = overlap))
}

# ---------------------------------------------------------------- extension 3: tyre choice

ROLE <- "chaser_new_compound_role"

#' First downward crossing on the tyre-choice grid; NA if none or already below at the start.
first_drop <- function(gaps, p, thr) {
  below <- which(p < thr)
  if (!length(below) || below[1] == 1) return(NA_real_)
  i <- below[1]
  round(gaps[i - 1] + (thr - p[i - 1]) * (gaps[i] - gaps[i - 1]) / (p[i] - p[i - 1]), 2)
}

run_tyre_choice <- function(pairs, base_model = "final_v1", outcome = "success_h3") {
  out <- file.path(EXT_OUT, "tyre_choice"); dir.create(out, recursive = TRUE, showWarnings = FALSE)
  counts <- dcast(pairs[in_core == 1 & !is.na(get(ROLE)), .N, by = c(ROLE, "split")], as.formula(paste(ROLE, "~ split")),
                  value.var = "N", fill = 0L)
  counts[, all := rowSums(.SD), .SDcols = setdiff(names(counts), ROLE)]
  train <- pairs[split == "train" & in_core == 1]
  obs <- train[!is.na(train[[outcome]])]
  band_labels <- c("(0, 1]", "(1, 2]", "(2, 3]", "(3, 4]", "(4, 6]")
  obs[, gap_band := cut(gap_before_sec, c(0, 1, 2, 3, 4, 6), labels = band_labels)]
  observed <- CJ(role = sort(unique(obs[[ROLE]])), gap_band = band_labels)
  setnames(observed, "role", ROLE)
  agg <- obs[, .(pairs = .N, successes = sum(get(outcome)), rate = mean(get(outcome))),
             by = c(ROLE, "gap_band")][, gap_band := as.character(gap_band)]
  observed <- merge(observed, agg, by = c(ROLE, "gap_band"), all.x = TRUE, sort = FALSE)
  observed[is.na(pairs), `:=`(pairs = 0L, successes = 0)]
  observed[, `:=`(rate = np_round(rate, 4), status = ifelse(get(ROLE) == "softest", "descriptive only, training seasons",
                                                           "descriptive, training seasons"))]
  sub <- copy(train[get(ROLE) %in% c("hardest", "middle")])
  sub[, middle := as.numeric(get(ROLE) == "middle")]
  base <- SPECS[[base_model]]
  sp <- base; sp$model_id <- paste0(base_model, "+middle"); sp$numeric <- c(base$numeric, "middle")
  m <- fit_model(sp, sub, outcome)
  stopifnot(m$converged)
  med <- sapply(base$numeric, function(c) median(as.numeric(sub[[c]]), na.rm = TRUE))
  gaps <- round((1:60) / 10, 1)
  curves <- list(); cross <- list()
  for (g in c("d1", "d23")) for (role in c("hardest", "middle")) {
    prof <- cbind(data.table(gap_before_sec = gaps, delay_group = g, era = most_common(sub$era)),
                  as.data.table(as.list(med)))[, middle := as.numeric(role == "middle")]
    p <- predict_model(m, prof)
    curves[[length(curves) + 1]] <- data.table(delay_group = g, compound_role = role, gap_sec = gaps, p_success = np_round(p, 4))
    cross[[length(cross) + 1]] <- data.table(delay_group = g, compound_role = role, gap_at_50 = first_drop(gaps, p, 0.5),
                                             gap_at_25 = first_drop(gaps, p, 0.25))
  }
  label <- "model-based, training seasons (in-sample)"
  coef <- model_coefficients(m)
  coef[, `:=`(estimate = np_round(estimate, 4), std_error = np_round(std_error, 4), status = label)]
  write_table(counts, file.path(out, "counts.csv"))
  write_table(observed, file.path(out, "observed_by_role.csv"))
  write_table(coef, file.path(out, "coefficients.csv"))
  write_table(rbindlist(curves)[, status := label], file.path(out, "curves.csv"))
  write_table(rbindlist(cross)[, status := label], file.path(out, "crossings.csv"))
  msg("extension 3 (tyre choice): %d pairs, %d races", m$n, m$races)
  invisible(list(counts = counts, observed = observed, coefficients = coef, crossings = rbindlist(cross)))
}

# ---------------------------------------------------------------- extension 4: neutralisation

neutralisation_rows <- function(pairs) {
  rows <- pairs[split == "train" & teammates == 0 & gap_before_sec > 0 & gap_before_sec <= 6]
  rows[, condition := fifelse(sc_in_window == 1 & vsc_in_window == 1, "SC_and_VSC",
                       fifelse(sc_in_window == 1, "SC_only",
                       fifelse(vsc_in_window == 1, "VSC_only",
                       fifelse(clean_window == 1, "clean_control", "other_unclean"))))]
  rows[, observed_gain_sec := gap_before_sec - signed_gap_comparison_sec]
  rows[]
}

gain_summary <- function(rows, resamples = 400, seed = 355) {
  race_ids <- sort(unique(rows$event_id))
  W <- race_weights(length(race_ids), resamples, seed)
  keys <- unique(rows[, .(condition, delay)])
  setorder(keys, condition, delay)
  rbindlist(lapply(seq_len(nrow(keys)), function(k) {
    group <- rows[keys[k], on = c("condition", "delay"), nomatch = NULL]
    known <- group[!is.na(observed_gain_sec)]
    f <- factor(known$event_id, levels = race_ids)
    s <- tapply(known$observed_gain_sec, f, sum); n <- tapply(known$observed_gain_sec, f, length)
    s[is.na(s)] <- 0; n[is.na(n)] <- 0
    den <- drop(W %*% n)
    draws <- ifelse(den > 0, drop(W %*% s) / den, NA_real_)
    races <- uniqueN(known$event_id)
    cbind(keys[k], data.table(pairs = nrow(group), completed = nrow(known), missing_gain = nrow(group) - nrow(known),
      races = races, mean_gain_sec = mean(known$observed_gain_sec), median_gain_sec = median(known$observed_gain_sec),
      p_lo_sec = if (races >= 2) unname(quantile(draws, 0.025, na.rm = TRUE)) else NA_real_,
      p_hi_sec = if (races >= 2) unname(quantile(draws, 0.975, na.rm = TRUE)) else NA_real_,
      draws_without_observations = sum(den == 0), resamples = resamples, seed = seed,
      interval_status = if (races >= 2) "race_percentile" else "unsupported_fewer_than_two_races",
      status = "descriptive; dry status unverified for neutralised rows"))
  }))
}

run_neutralisation <- function(pairs, resamples = 400, seed = 355) {
  out <- file.path(EXT_OUT, "neutralisation"); dir.create(out, recursive = TRUE, showWarnings = FALSE)
  rows <- neutralisation_rows(pairs)
  ev <- "training observations, 2018-2023"
  gain <- gain_summary(rows, resamples, seed)[, evidence := ev]
  follow <- rate_summary(rows, c("condition", "delay"), "success_common_h3", resamples, seed)[, evidence := ev]
  cohort <- rows[, .(pairs = .N), keyby = .(condition, exclusion_reason)]
  write_table(gain, file.path(out, "timing_gain.csv"))
  write_table(follow, file.path(out, "common_lap_followup.csv"))
  write_table(cohort, file.path(out, "cohort_counts.csv"))
  invisible(list(gain = gain, followup = follow, cohort = cohort))
}

run_extensions <- function(pairs = read_pairs(), resamples = 400, seed = 355) {
  dir.create(EXT_OUT, recursive = TRUE, showWarnings = FALSE)
  obs <- observed_by_gap(pairs, resamples, seed)
  write_table(obs, file.path(EXT_OUT, "observed_by_gap.csv"))
  nr <- fread(file.path(R_DERIVED, "no_response.csv"), colClasses = list(character = "event_id"))
  write_table(no_response_counts(nr), file.path(EXT_OUT, "no_response_counts.csv"))
  list(execution = run_execution(pairs), defender = run_defender(pairs, resamples, seed),
       tyre_choice = run_tyre_choice(pairs), neutralisation = run_neutralisation(pairs, resamples, seed))
}

if (sys.nframe() == 0) invisible(run_extensions())
