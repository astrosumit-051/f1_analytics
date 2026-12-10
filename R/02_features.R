# 02_features.R: decision-time features and the two 2024 candidate terms.
#
# R translation of pipeline/features.py (issue #10) and pipeline/candidates.py
# (issue #14). Every feature is known at the end of the reference lap, the moment
# the chaser's team makes the call:
#   * tyre ages and their difference (chaser minus leader);
#   * cars crossing the line between the two drivers;
#   * the circuit's median pit-lane time and overtaking difficulty, from the 2018 to
#     2023 training races only;
#   * projected rejoin traffic (DECISIONS D-006): cars that would be up to 2 s ahead
#     of the first stopper after a stop of the circuit's median length;
#   * recent pace difference over the last three clean laps, and track temperature.
# The first stopper's pit-lane time is an extension column, known only after the stop.
# No outcome column is read.

if (!exists("ROOT")) source(Find(file.exists, file.path(c(".", "..", "../.."), "R", "setup.R")))
source(file.path(ROOT, "R", "01_pairs.R"))

TRAFFIC_WINDOW_SEC <- 2
FEATURE_COLS <- c("year", "round", "DriverId", "LapNumber", "Time_sec", "LapTime_sec", "TrackStatus",
                  "Position", "TyreLife", "IsAccurate", "PitInTime_sec", "PitOutTime_sec", "Deleted",
                  "TrackTemp", "archive_observed_TrackTemp")

# ---------------------------------------------------------------- circuit tables

#' Position gains and car-laps on the eligible green laps of one race.
#'
#' A lap counts only if every car is on track status 1, no car has an in-lap or
#' out-lap, and the same cars were classified on the lap before; lap 1 is excluded.
event_overtaking <- function(ev_laps, ev_stops) {
  pos <- dcast(ev_laps[!is.na(Position)], LapNumber ~ DriverId, value.var = "Position", fun.aggregate = mean)
  laps_with_pos <- pos$LapNumber
  pos <- as.matrix(pos[, -1]); rownames(pos) <- laps_with_pos
  green <- ev_laps[, .(green = all(TrackStatus %in% "1")), by = LapNumber]
  green_laps <- green$LapNumber[green$green]
  pit_laps <- union(ev_stops$stop_lap, ev_stops$outlap_number)
  gains <- 0; car_laps <- 0
  for (k in laps_with_pos) {
    if (k < 2 || !((k - 1) %in% laps_with_pos) || k %in% pit_laps || !(k %in% green_laps)) next
    prev <- setNames(pos[as.character(k - 1), ], colnames(pos))
    cur <- setNames(pos[as.character(k), ], colnames(pos))
    prev <- prev[!is.na(prev)]; cur <- cur[!is.na(cur)]
    if (!setequal(names(prev), names(cur))) next
    gains <- gains + sum(pmax(prev - cur[names(prev)], 0))
    car_laps <- car_laps + length(cur)
  }
  c(gains = gains, car_laps = car_laps)
}

#' Per-circuit pit-lane median and overtaking difficulty from training seasons only.
circuit_tables <- function(laps, stops, catalog) {
  circuit_of <- setNames(catalog$circuitRef, catalog$event_id)
  year_of <- setNames(catalog$year, catalog$event_id)
  ms <- stops[pitlane_elapsed_sec >= 10 & pitlane_elapsed_sec <= 60]   # plausible stops only
  ms[, circuitRef := circuit_of[event_id]]
  ms[, year := year_of[event_id]]
  pit <- ms[year <= LAST_TRAIN_YEAR, .(pit = median(pitlane_elapsed_sec)), by = circuitRef]
  pit <- setNames(pit$pit, pit$circuitRef)
  # A circuit with no training race takes the median of its first race.
  first_event <- catalog[order(year, round), .(event_id = event_id[1]), by = circuitRef]
  for (i in seq_len(nrow(first_event))) {
    cr <- first_event$circuitRef[i]
    if (!(cr %in% names(pit))) {
      warning(sprintf("Historical reproduction only: %s uses pit-lane times from %s, unavailable before that race. No live use; see D-021.",
                      cr, first_event$event_id[i]), call. = FALSE)
      pit[cr] <- median(ms[event_id == first_event$event_id[i]]$pitlane_elapsed_sec)
    }
  }
  train_laps <- laps[year <= LAST_TRAIN_YEAR]
  train_stops <- stops[year <= LAST_TRAIN_YEAR]
  per_event <- rbindlist(lapply(split(train_laps, by = "event_id"), function(ev_laps) {
    ev <- ev_laps$event_id[1]
    g <- event_overtaking(ev_laps, train_stops[event_id == ev])
    data.table(circuitRef = circuit_of[[ev]], gains = g[["gains"]], car_laps = g[["car_laps"]])
  }))
  totals <- per_event[, .(gains = sum(gains), car_laps = sum(car_laps)), by = circuitRef][car_laps > 0]
  ot <- setNames(totals$gains / totals$car_laps, totals$circuitRef)
  out <- data.table(circuitRef = names(pit), circuit_pitlane_median_sec = unname(pit))
  out[, overtaking_difficulty := unname(ot[circuitRef])]
  out[, overtaking_imputed := as.integer(is.na(overtaking_difficulty))]
  out[is.na(overtaking_difficulty), overtaking_difficulty := median(ot)]   # training-circuit median
  out
}

# ---------------------------------------------------------------- pair-level features

#' Cars crossing the line strictly between drivers a and b at the end of `lap`.
cars_between <- function(time, a, b, lap) {
  if (lap > nrow(time) || all(is.na(time[lap, ]))) return(NA_integer_)
  row <- time[lap, ]
  ta <- if (a %in% names(row)) row[[a]] else NA
  tb <- if (b %in% names(row)) row[[b]] else NA
  if (!(is.finite(ta) && is.finite(tb))) return(NA_integer_)
  others <- row[!(names(row) %in% c(a, b)) & !is.na(row)]
  sum(others > min(ta, tb) & others < max(ta, tb))
}

#' Projected rejoin traffic (D-006): other cars, the rival excluded, whose next line
#' crossing after the first stopper's crossing at the end of the reference lap
#' (their last crossing plus their last lap time) falls between P - 2 s and P s
#' later, where P is the circuit's median pit-lane time.
projected_traffic <- function(crossings, t, drv, exclude, pit_sec) {
  if (!(is.finite(t) && is.finite(pit_sec))) return(NA_integer_)
  x <- crossings[!(DriverId %in% c(drv, exclude)) & Time_sec <= t]
  setorder(x, Time_sec)
  # Each car's latest crossing, and its latest known lap time (pandas groupby().last()).
  last <- x[, .(Time_sec = Time_sec[.N], LapTime_sec = {v <- LapTime_sec[!is.na(LapTime_sec)]; if (length(v)) v[length(v)] else NA_real_}),
            by = DriverId]
  behind_by <- last$Time_sec + last$LapTime_sec - t
  behind_by <- behind_by[!is.na(behind_by)]
  sum(behind_by >= pit_sec - TRAFFIC_WINDOW_SEC & behind_by < pit_sec)
}

#' Add the decision-time features and the pit-lane extension columns to `pairs`.
add_features <- function(pairs, laps, stops, circuits) {
  pairs <- copy(pairs)
  pairs[, c("circuit_pitlane_median_sec", "overtaking_difficulty", "overtaking_imputed") := NULL]
  pairs <- merge(pairs, circuits, by = "circuitRef", all.x = TRUE, sort = FALSE)
  feats <- list()
  for (event in unique(pairs$event_id)) {
    ev_laps <- laps[event_id == event]
    ev_stops <- stops[event_id == event]
    ev <- make_event_features(ev_laps, ev_stops)
    grp <- pairs[event_id == event]
    for (i in seq_len(nrow(grp))) {
      p <- grp[i]
      c <- p$chaser; l <- p$leader; r <- p$ref_lap; d <- p$delay
      first <- if (d >= 0) c else l
      rival <- if (d >= 0) l else c
      first_stop <- if (d >= 0) p$chaser_stop_lap else p$leader_stop_lap
      stop_row <- ev_stops[driver_ref == first & stop_lap == first_stop]
      pitlane <- if (nrow(stop_row)) stop_row$pitlane_elapsed_sec[1] else NA_real_
      if (is.na(pitlane) || pitlane < 10 || pitlane > 60) pitlane <- NA_real_   # red flag or mismatch
      t_first <- at(ev$time, first, r, NA_real_)
      feats[[length(feats) + 1]] <- list(
        battle_id = p$battle_id,
        chaser_tyre_age = at(ev$tyre, c, r, NA_real_),
        leader_tyre_age = at(ev$tyre, l, r, NA_real_),
        cars_between_at_ref = cars_between(ev$time, c, l, r),
        rejoin_traffic_cars = projected_traffic(ev$crossings, t_first, first, rival, p$circuit_pitlane_median_sec),
        first_stopper_pitlane_sec = pitlane,
        first_stopper_pitlane_excess_sec = pitlane - ev$race_median_pitlane)
    }
  }
  feats <- rbindlist(feats)
  drop <- setdiff(intersect(names(feats), names(pairs)), "battle_id")
  if (length(drop)) pairs[, (drop) := NULL]
  pairs <- merge(pairs, feats, by = "battle_id", all.x = TRUE, sort = FALSE)
  pairs[, tyre_age_diff := chaser_tyre_age - leader_tyre_age]
  pairs
}

#' Lookups for the feature step: line-crossing times and tyre ages by lap and driver,
#' every timed crossing, and the race's median pit-lane time over plausible stops.
make_event_features <- function(ev_laps, ev_stops) {
  drivers <- sort(unique(ev_laps$DriverId))
  cell <- cbind(ev_laps$LapNumber, match(ev_laps$DriverId, drivers))
  grid <- function(values) {
    m <- matrix(NA_real_, max(ev_laps$LapNumber), length(drivers), dimnames = list(NULL, drivers))
    m[cell] <- values
    m
  }
  plausible <- ev_stops$pitlane_elapsed_sec
  plausible <- plausible[!is.na(plausible) & plausible >= 10 & plausible <= 60]
  list(time = grid(ev_laps$Time_sec), tyre = grid(ev_laps$TyreLife),
       crossings = ev_laps[!is.na(Time_sec), .(DriverId, Time_sec, LapTime_sec)],
       race_median_pitlane = if (length(plausible)) median(plausible) else NA_real_)
}

# ---------------------------------------------------------------- 2024 candidates

PACE_LAPS <- 3
MIN_LAPS <- 2

#' Recent pace difference (chaser minus leader median lap time over the reference lap
#' and the two before it, clean laps only) and track temperature on the reference lap.
add_candidates <- function(pairs, laps) {
  clean <- laps$TrackStatus %in% "1" & laps$IsAccurate %in% "True" & !(laps$Deleted %in% "True") &
    is.na(laps$PitInTime_sec) & is.na(laps$PitOutTime_sec) & !is.na(laps$LapTime_sec)
  lap_key <- paste(laps$event_id, laps$DriverId, laps$LapNumber)
  pace_of <- setNames(ifelse(clean, laps$LapTime_sec, NA_real_), lap_key)
  temp_of <- setNames(ifelse(is.na(laps$TrackTemp), laps$archive_observed_TrackTemp, laps$TrackTemp), lap_key)
  recent <- function(ev, drv, ref) {
    v <- pace_of[paste(ev, drv, (ref - PACE_LAPS + 1):ref)]
    v <- v[!is.na(v)]
    if (length(v) >= MIN_LAPS) median(v) else NA_real_
  }
  pc <- mapply(recent, pairs$event_id, pairs$chaser, pairs$ref_lap)
  pl <- mapply(recent, pairs$event_id, pairs$leader, pairs$ref_lap)
  temp <- unname(temp_of[paste(pairs$event_id, pairs$chaser, pairs$ref_lap)])
  cand <- data.table(battle_id = pairs$battle_id,
                     recent_pace_diff_sec = np_round(unname(pc - pl), 3),
                     track_temp_c = np_round(temp, 1))
  cand
}

# ---------------------------------------------------------------- step

#' Step 2: add features and candidates to R/output/derived/pairs.csv and write
#' tuning_candidates.csv.
run_features <- function(raw) {
  raw_data <- load_raw(raw, lap_cols = FEATURE_COLS)
  laps <- raw_data$laps; stops <- raw_data$stops; catalog <- raw_data$catalog
  circuits <- circuit_tables(laps, stops, catalog)
  pairs <- fread(file.path(R_DERIVED, "pairs.csv"), na.strings = "NA",
                 colClasses = list(character = c("battle_id", "event_id")))
  order_ids <- pairs$battle_id
  pairs <- add_features(pairs, laps, stops, circuits)
  cand <- add_candidates(pairs[match(order_ids, battle_id)], laps)
  write_table(cand, file.path(R_DERIVED, "tuning_candidates.csv"))
  pairs[, c("recent_pace_diff_sec", "track_temp_c") := NULL]
  pairs <- merge(pairs, cand, by = "battle_id", all.x = TRUE, sort = FALSE)
  pairs <- to_contract(pairs[match(order_ids, battle_id)], "pairs")
  write_table(pairs, file.path(R_DERIVED, "pairs.csv"))
  msg("features added to %d pairs; %d circuits", nrow(pairs), nrow(circuits))
  invisible(pairs)
}

if (sys.nframe() == 0) {
  args <- commandArgs(trailingOnly = TRUE)
  if (length(args) != 1) stop("usage: Rscript R/02_features.R <path to F1_Pit_Wall_2018_2026>")
  run_features(args[1])
}
