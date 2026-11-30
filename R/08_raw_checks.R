# 08_raw_checks.R: checks that need the raw snapshot.
#
# R translation of analysis/sensitivity/raw_checks.py. Pass the raw folder's path:
#     Rscript R/08_raw_checks.R <F1_Pit_Wall_2018_2026>
#
# Rates of any outcome (success_*, no response) are computed on the 2018-2023
# training seasons only. For other seasons the script counts pairs by split and
# exclusion reason, which uses no outcome. One difference from the Python: the
# missing three-lap outcome table covers the training seasons only, because the R
# loader blanks every outcome column of 2024-2026, the follow-up status included
# (DECISIONS D-017); the held-out counts in the report come from the Python run.
#
# Writes to R/output/sensitivity/:
#   exclusion_reasons_by_split.csv, missing_h3_by_split.csv (training only),
#   train_excluded_rates.csv, train_missing_outcomes.csv, traffic_proxy.csv,
#   no_response_rate.csv.

if (!exists("ROOT")) source(Find(file.exists, file.path(c(".", "..", "../.."), "R", "setup.R")))
source(file.path(ROOT, "R", "02_features.R"))

SENS_OUT <- file.path(R_OUT, "sensitivity")
SPLITS <- c("train", "tune", "test", "transfer")
BANDS <- c(0, 2, 4, 6)
BAND_LABELS <- c("0-2 s", "2-4 s", "4-6 s")

#' Track-status and timing flags over laps lo..hi of both drivers of each pair.
#' A lap with no row for a driver is skipped, as in the Python.
lap_flags <- function(laps, rows, lo, hi, prefix) {
  win <- rows[, .(driver = c(chaser, leader)), by = .(battle_id, event_id, lo = get(lo), hi = get(hi))]
  win <- win[, .(LapNumber = if (hi >= lo) lo:hi else integer(0)), by = .(battle_id, event_id, driver)]
  hit <- laps[win, on = .(event_id, DriverId = driver, LapNumber), nomatch = NULL]
  f <- hit[, .(yellow = any(grepl("2", TrackStatus, fixed = TRUE)),
               sc_vsc_red = any(grepl("[4567]", TrackStatus)),
               deleted = any(Deleted %in% "True"), generated = any(FastF1Generated %in% "True"),
               no_time = any(is.na(Time_sec))), by = battle_id]
  f <- merge(rows[, .(battle_id)], f, by = "battle_id", all.x = TRUE)
  for (col in setdiff(names(f), "battle_id")) set(f, which(is.na(f[[col]])), col, FALSE)
  setnames(f, setdiff(names(f), "battle_id"), paste0(prefix, setdiff(names(f), "battle_id")))
  f
}

#' Every pair that meets the other core conditions, with its exclusion detail.
flag_table <- function(laps, pairs) {
  elig <- pairs[teammates == 0 & delay >= 1 & delay <= 3 & gap_before_sec > 0 & gap_before_sec <= 6]
  elig[, follow_lo := comparison_lap + 1L][, follow_hi := comparison_lap + 3L]
  out <- elig[, .(battle_id, event_id, split, exclusion_reason, in_core, horizon3_status, gap_before_sec,
                  success_h0, success_h3)]
  out <- merge(out, lap_flags(laps, elig, "ref_lap", "comparison_lap", "win_"), by = "battle_id")
  out <- merge(out, lap_flags(laps, elig, "follow_lo", "follow_hi", "fu_"), by = "battle_id")
  out[, exclusion_detail := fcase(
    exclusion_reason == "non_green" & !win_sc_vsc_red, "non_green: local yellow only",
    exclusion_reason == "non_green", "non_green: safety car, VSC or red",
    exclusion_reason == "timing" & (win_no_time | win_generated), "timing: time missing or generated",
    exclusion_reason == "timing", "timing: deleted lap only",
    rep_len(TRUE, .N), exclusion_reason)]
  out[, h3_missing_detail := fcase(
    horizon3_status == "ok", "ok",
    horizon3_status == "neutralised" & !fu_sc_vsc_red, "neutralised: local yellow only",
    horizon3_status == "neutralised", "neutralised: safety car, VSC or red",
    horizon3_status == "missing_timing" & (fu_no_time | fu_generated), "missing_timing: time missing or generated",
    horizon3_status == "missing_timing", "missing_timing: deleted lap only",
    rep_len(TRUE, .N), horizon3_status)]
  out[]
}

#' Counts of `column` by split, with an `all` column.
by_split <- function(frame, column, splits = SPLITS) {
  t <- dcast(frame[, .N, by = c(column, "split")], as.formula(paste0("`", column, "` ~ split")),
             value.var = "N", fill = 0L)
  for (s in setdiff(splits, names(t))) set(t, j = s, value = 0L)
  t <- t[, c(column, splits), with = FALSE]
  t[, all := rowSums(.SD), .SDcols = splits]
  setorderv(t, column)
  t[]
}

#' Training only: ahead at the later out-lap for core pairs and two excluded groups.
train_rates <- function(flags) {
  tr <- flags[split == "train" & !is.na(success_h0)]
  tr[, gap_band := cut(gap_before_sec, BANDS, labels = BAND_LABELS)]
  groups <- list(core = tr$in_core == 1,
                 "excluded: local yellow only" = tr$exclusion_detail == "non_green: local yellow only",
                 "excluded: deleted lap only" = tr$exclusion_detail == "timing: deleted lap only")
  rbindlist(lapply(names(groups), function(name) {
    d <- tr[groups[[name]]]
    rbind(data.table(group = name, gap_band = "all", pairs = nrow(d), races = uniqueN(d$event_id),
                     ahead_at_later_out_lap = mean(d$success_h0)),
          d[, .(group = name, pairs = .N, races = uniqueN(event_id), ahead_at_later_out_lap = mean(success_h0)),
            keyby = .(band = gap_band)][, .(group, gap_band = as.character(band), pairs, races, ahead_at_later_out_lap)])
  }))
}

#' Training only: missing three-lap outcomes and the success rate under three readings.
train_missing <- function(pairs) {
  tr <- pairs[in_core == 1 & split == "train"]
  miss <- tr[is.na(success_h3)]
  complete <- tr[!is.na(success_h3)]
  h0 <- tr[!is.na(success_h0)]
  hold <- mean(complete[success_h0 == 1]$success_h3)
  recoded <- fifelse(is.na(tr$success_h3) & tr$success_h0 %in% 0, 0L, tr$success_h3)
  data.table(quantity = c("training core pairs", "missing 3-lap outcome",
                          "missing but behind at the later out-lap (a known failure)",
                          "missing and ahead at the later out-lap", "missing with no immediate outcome either",
                          "complete-case success rate", "P(ahead at later out-lap), all pairs with it",
                          "P(stays ahead 3 laps | ahead at later out-lap), complete pairs",
                          "two-part success rate (product of the two lines above)",
                          "success rate with known failures recoded to 0"),
             value = c(nrow(tr), nrow(miss), sum(miss$success_h0 %in% 0), sum(miss$success_h0 %in% 1),
                       sum(is.na(miss$success_h0)), mean(complete$success_h3), mean(h0$success_h0), hold,
                       mean(h0$success_h0) * hold, mean(recoded, na.rm = TRUE)))
}

#' Cars crossing the line up to 2 s ahead of `drv` at the end of `lap`, on any lap.
observed_traffic <- function(time, drv, lap, exclude) {
  if (lap < 1 || lap > nrow(time) || all(is.na(time[lap, ])) || !(drv %in% colnames(time))) return(NA_real_)
  mine <- time[lap, drv]
  if (!is.finite(mine)) return(NA_real_)
  others <- time[, !(colnames(time) %in% c(drv, exclude)), drop = FALSE]
  sum(colSums(others < mine & others >= mine - TRAFFIC_WINDOW_SEC, na.rm = TRUE) > 0)
}

#' Training only: projected rejoin traffic (D-006) against the traffic met at the end
#' of the out-lap, for several assumed pit losses.
traffic <- function(laps, stops, pairs) {
  core <- pairs[in_core == 1 & split == "train"]
  offsets <- c(0, 2, 4, 6, 8, 10)
  res <- rbindlist(lapply(unique(core$event_id), function(event) {
    ev_stops <- stops[event_id == event]
    ev <- make_event_features(laps[event_id == event], ev_stops)
    grp <- core[event_id == event]
    rbindlist(lapply(seq_len(nrow(grp)), function(i) {
      p <- grp[i]
      s <- ev_stops[driver_ref == p$chaser & stop_lap == p$chaser_stop_lap]
      outlap <- if (nrow(s)) as.integer(s$outlap_number[1]) else as.integer(p$chaser_stop_lap) + 1L
      t <- at(ev$time, p$chaser, p$ref_lap, NA_real_)
      c(list(observed = observed_traffic(ev$time, p$chaser, outlap, p$leader)),
        setNames(lapply(offsets, function(o) as.numeric(projected_traffic(ev$crossings, t, p$chaser, p$leader,
                                                                         p$circuit_pitlane_median_sec - o))),
                 paste0("o", offsets)))
    }))
  }))
  rbindlist(lapply(offsets, function(o) {
    pr <- res[[paste0("o", o)]]; obs <- res$observed
    ok <- is.finite(obs) & is.finite(pr)
    data.table(assumed_pit_loss = sprintf("pit-lane median - %d s", o), pairs = sum(ok),
               same_count_share = mean(obs[ok] == pr[ok]), correlation = cor(obs[ok], pr[ok]),
               mean_projected = mean(pr[ok]), mean_observed = mean(obs[ok]))
  }))
}

#' Training only: every chaser stop with a different-team rival 0-6 s ahead (D-016),
#' and whether that rival stopped within three laps.
response_records <- function(laps, stops) {
  laps <- laps[year <= LAST_TRAIN_YEAR]
  stops <- stops[as.integer(substr(event_id, 1, 4)) <= LAST_TRAIN_YEAR]
  rbindlist(lapply(sort(unique(laps$event_id)), function(event) {
    ev_stops <- stops[event_id == event]
    ev <- make_event(laps[event_id == event], ev_stops)
    out <- list()
    for (i in seq_len(nrow(ev_stops))) {
      a <- ev_stops[i]
      p <- as.integer(a$stop_lap); c <- a$driver_ref; r <- p - 1L
      if (r < 1 || r > nrow(ev$time) || all(is.na(ev$time[r, ]))) next
      tc <- lap_time(ev, c, r)
      if (!is.finite(tc) || in_pits_at(ev, c, tc)) next
      ahead <- ev$time[r, ]
      ahead <- ahead[names(ahead) != c & !is.na(ahead)]
      ahead <- sort(ahead[tc - ahead > 0 & tc - ahead <= 6], decreasing = TRUE)   # nearest first
      for (rank in seq_along(ahead)) {
        l <- names(ahead)[rank]; tl <- ahead[[rank]]
        if (in_pits_at(ev, l, tl) || isTRUE(at(ev$team, c, r) == at(ev$team, l, r))) next
        l_stops <- sort(ev$stop_laps[[l]])
        if (any(l_stops >= p - MAX_DELAY & l_stops < p)) next   # the rival stopped first
        fc <- lap_window(ev, c, r, a$outlap_number); fl <- lap_window(ev, l, r, a$outlap_number)
        clean <- exclusion_reason(fc, fl, a$old_compound %in% DRY && a$new_compound %in% DRY) == "none" &&
          fl$dry_compound
        answer <- l_stops[l_stops >= p & l_stops <= p + MAX_DELAY] - p
        n_c <- sum(ev$stop_laps[[c]] < p); n_l <- sum(l_stops < p)
        last_l <- if (l %in% names(ev$last_lap)) ev$last_lap[[l]] else 0
        out[[length(out) + 1]] <- list(event_id = event, chaser = c, leader = l, chaser_stop_lap = p,
          gap_before_sec = tc - tl, nearest_rival = rank == 1, clean = clean,
          rival_ran_three_more_laps = last_l >= p + MAX_DELAY,
          cycle = if (n_c == n_l) "same" else if (n_l > n_c) "rival on a later cycle" else "rival on an earlier cycle",
          response = if (length(answer)) paste0("d", answer[1]) else "none")
      }
    }
    rbindlist(out)
  }))
}

response_rate <- function(rec) {
  rec <- rec[clean & rival_ran_three_more_laps]
  rec[, gap_band := cut(gap_before_sec, BANDS, labels = BAND_LABELS)]
  one <- function(scope, cycle, band, d) {
    n <- nrow(d); cnt <- function(x) sum(d$response == x)
    later <- n - cnt("d0")
    data.table(scope = scope, cycle = cycle, gap_band = band, records = n, races = uniqueN(d$event_id),
               same_lap = cnt("d0"), d1 = cnt("d1"), d2 = cnt("d2"), d3 = cnt("d3"), no_response = cnt("none"),
               no_response_share = if (n) cnt("none") / n else NA_real_,
               no_response_share_excl_same_lap = if (later) cnt("none") / later else NA_real_)
  }
  rows <- list()
  for (scope in c("all rivals 0-6 s ahead", "nearest rival only")) {
    d0 <- if (scope == "nearest rival only") rec[nearest_rival == TRUE] else rec
    for (cy in c("same", "rival on a later cycle", "rival on an earlier cycle")) {
      d1 <- d0[cycle == cy]
      rows[[length(rows) + 1]] <- one(scope, cy, "all", d1)
      for (b in BAND_LABELS) if (any(d1$gap_band == b, na.rm = TRUE)) rows[[length(rows) + 1]] <- one(scope, cy, b, d1[gap_band == b])
    }
  }
  rbindlist(rows)
}

run_raw_checks <- function(raw, pairs = read_pairs()) {
  dir.create(SENS_OUT, recursive = TRUE, showWarnings = FALSE)
  raw_data <- load_raw(raw, lap_cols = union(LAP_COLS, FEATURE_COLS))
  laps <- raw_data$laps; stops <- raw_data$stops
  flags <- flag_table(laps, pairs)
  write_table(by_split(flags, "exclusion_detail"), file.path(SENS_OUT, "exclusion_reasons_by_split.csv"))
  write_table(by_split(flags[in_core == 1 & split == "train"], "h3_missing_detail", "train"),
              file.path(SENS_OUT, "missing_h3_by_split.csv"))
  write_table(train_rates(flags), file.path(SENS_OUT, "train_excluded_rates.csv"))
  write_table(train_missing(pairs), file.path(SENS_OUT, "train_missing_outcomes.csv"))
  write_table(traffic(laps, stops, pairs), file.path(SENS_OUT, "traffic_proxy.csv"))
  write_table(response_rate(response_records(laps, stops)), file.path(SENS_OUT, "no_response_rate.csv"))
  msg("raw checks written to %s", SENS_OUT)
}

if (sys.nframe() == 0) {
  args <- commandArgs(trailingOnly = TRUE)
  if (length(args) != 1) stop("usage: Rscript R/08_raw_checks.R <path to F1_Pit_Wall_2018_2026>")
  run_raw_checks(args[1])
}
