# 01_pairs.R: build the `pairs` and `no_response` tables from the raw snapshot.
#
# R translation of pipeline/build_pairs.py (issue #9). Definitions are in
# contracts/README.md. In short:
#   * a pair is two drivers in one race whose stops are at most three laps apart;
#   * the reference lap is the lap before the first of the two stops, and the car
#     behind at its end is the chaser;
#   * the comparison lap is the later of the two out-laps;
#   * a follow-up interrupted by a stop, neutralisation, rain, retirement or missing
#     timing makes the outcome NA, never a failure.
#
# Like the Python, this step writes outcome columns for every season (it builds the
# handoff table) but never prints or summarises an outcome, so it reads none.

if (!exists("ROOT")) source(Find(file.exists, file.path(c(".", "..", "../.."), "R", "setup.R")))

# ---------------------------------------------------------------- raw data

LAP_COLS <- c("year", "round", "DriverId", "Team", "LapNumber", "Time_sec", "TrackStatus",
              "Rainfall", "Compound", "Deleted", "FastF1Generated", "TyreLife")

#' Read the three raw files. `raw` is the folder of the F1 Pit Wall snapshot.
load_raw <- function(raw, lap_cols = LAP_COLS) {
  laps <- fread(file.path(raw, "all_laps_enriched.csv"), select = lap_cols,
                colClasses = list(character = intersect(c("TrackStatus", "DriverId", "Deleted",
                                                          "FastF1Generated", "Rainfall", "IsAccurate"),
                                                        lap_cols)),
                na.strings = "")
  laps[, event_id := sprintf("%d_%02d", year, as.integer(round))]
  laps[, LapNumber := as.integer(LapNumber)]
  if (all(c("Deleted", "FastF1Generated", "Rainfall") %in% lap_cols)) {
    # A lap's timing is usable only if it has a line-crossing time, was not deleted
    # (a missing flag counts as not usable) and was not filled in by FastF1.
    laps[, lap_ok := !is.na(Time_sec) & Deleted %in% "False" & FastF1Generated %in% "False"]
    laps[, green := TrackStatus %in% "1"]
    laps[, dry := Rainfall %in% "False"]          # missing rain flag counts as not dry
  }
  stops <- fread(file.path(raw, "all_pit_stops.csv"), na.strings = "")
  stops <- stops[stop_status == "matched"]
  stops[, outlap_number := as.integer(outlap_number)]
  catalog <- fread(file.path(raw, "completed_race_catalog.csv"), na.strings = "")
  list(laps = laps, stops = stops, catalog = catalog)
}

# ---------------------------------------------------------------- one race

#' Lap-by-driver lookups for one race (the Python `Event` class).
#'
#' Each matrix has one row per lap number and one column per driver; a lap with no
#' row for that driver is FALSE (flags) or NA (values).
make_event <- function(ev_laps, ev_stops) {
  drivers <- sort(unique(ev_laps$DriverId))
  n_lap <- max(ev_laps$LapNumber)
  cell <- cbind(ev_laps$LapNumber, match(ev_laps$DriverId, drivers))
  grid <- function(values, fill) {
    m <- matrix(fill, n_lap, length(drivers), dimnames = list(NULL, drivers))
    m[cell] <- values
    m
  }
  used <- HARDNESS[HARDNESS %in% c(ev_stops$new_compound, ev_stops$old_compound)]
  role_names <- switch(as.character(length(used)), "1" = "only", "2" = c("softer", "harder"),
                       "3" = c("softest", "middle", "hardest"), used)
  list(
    drivers = drivers,
    exists = grid(TRUE, FALSE),
    time = grid(ev_laps$Time_sec, NA_real_),
    green = grid(ev_laps$green, FALSE),
    dry = grid(ev_laps$dry, FALSE),
    lap_ok = grid(ev_laps$lap_ok, FALSE),
    dry_compound = grid(ev_laps$Compound %in% DRY, FALSE),
    status = grid(ifelse(is.na(ev_laps$TrackStatus), "nan", ev_laps$TrackStatus), ""),
    team = grid(ev_laps$Team, NA_character_),
    stops = ev_stops,
    stop_laps = split(ev_stops$stop_lap, ev_stops$driver_ref),
    last_lap = tapply(ev_laps$LapNumber, ev_laps$DriverId, max),
    compound_role = setNames(role_names, used)
  )
}

#' Value of a lap-by-driver matrix, or `fill` when the lap or driver is absent.
at <- function(m, drv, lap, fill = NA) {
  if (lap < 1 || lap > nrow(m) || !(drv %in% colnames(m))) return(fill)
  m[lap, drv]
}

#' Line-crossing time of a driver at the end of a lap (NA if untimed).
lap_time <- function(ev, drv, lap) at(ev$time, drv, lap, NA_real_)

#' Was the driver in the pit lane at this session clock time?
in_pits_at <- function(ev, drv, clock) {
  s <- ev$stops[ev$stops$driver_ref == drv]
  any(s$pit_entry_sec <= clock & s$pit_exit_sec > clock, na.rm = TRUE)
}

#' Did the driver make a stop in laps lo..hi other than the stop on lap `own`?
other_stop <- function(ev, drv, lo, hi, own) {
  s <- ev$stop_laps[[drv]]
  any(s >= lo & s <= hi & s != own)
}

#' Conditions over laps lo..hi for one driver. Any missing lap makes every flag FALSE.
lap_window <- function(ev, drv, lo, hi) {
  laps <- if (hi >= lo) lo:hi else integer(0)
  none <- list(complete = FALSE, green = FALSE, dry = FALSE, timing_ok = FALSE,
               dry_compound = FALSE, sc = FALSE, vsc = FALSE)
  if (!(drv %in% ev$drivers) || any(laps < 1 | laps > nrow(ev$exists))) return(none)
  if (!all(ev$exists[laps, drv])) return(none)
  codes <- paste(ev$status[laps, drv], collapse = "")
  list(complete = TRUE,
       green = all(ev$green[laps, drv]),
       dry = all(ev$dry[laps, drv]),
       timing_ok = all(ev$lap_ok[laps, drv]),
       dry_compound = all(ev$dry_compound[laps, drv]),
       sc = grepl("4", codes, fixed = TRUE),                                 # safety car
       vsc = grepl("6", codes, fixed = TRUE) || grepl("7", codes, fixed = TRUE))  # VSC
}

#' Why laps lo..hi after the comparison lap are, or are not, a clean follow-up.
follow_up_status <- function(ev, c, l, lo, hi) {
  if (hi < lo) return("ok")
  last <- function(d) if (d %in% names(ev$last_lap)) ev$last_lap[[d]] else 0
  if (last(c) < hi || last(l) < hi) return("retired")
  if (other_stop(ev, c, lo, hi, -1) || other_stop(ev, l, lo, hi, -1)) return("stop")
  fc <- lap_window(ev, c, lo, hi)
  fl <- lap_window(ev, l, lo, hi)
  if (!(fc$complete && fl$complete)) return("missing_timing")
  if (!(fc$green && fl$green)) return("neutralised")
  if (!(fc$dry && fl$dry)) return("wet")
  if (!(fc$timing_ok && fl$timing_ok)) return("missing_timing")
  "ok"
}

#' 1 if the chaser crosses the line before the leader at the end of every lap lo..hi,
#' 0 if not, NA if any of those laps is untimed for either car.
ahead_throughout <- function(ev, c, l, lo, hi) {
  tc <- vapply(lo:hi, function(k) lap_time(ev, c, k), numeric(1))
  tl <- vapply(lo:hi, function(k) lap_time(ev, l, k), numeric(1))
  if (any(!is.finite(tc) | !is.finite(tl))) return(NA_integer_)
  as.integer(all(tc < tl))
}

#' Success judged from lap `start` over `len` more laps; NA if the follow-up from
#' lap `follow_from` is interrupted.
outcome <- function(ev, c, l, start, len, follow_from) {
  if (follow_up_status(ev, c, l, follow_from, start + len) != "ok") return(NA_integer_)
  ahead_throughout(ev, c, l, start, start + len)
}

#' First failing check for the window from the reference lap to the comparison lap.
exclusion_reason <- function(fc, fl, compounds_dry) {
  if (!(fc$complete && fl$complete)) return("incomplete")
  if (!(fc$green && fl$green)) return("non_green")
  if (!(fc$dry && fl$dry)) return("wet")
  if (!(fc$timing_ok && fl$timing_ok)) return("timing")
  if (!compounds_dry) return("non_dry_compound")
  "none"
}

role_of <- function(ev, compound) {
  if (!is.na(compound) && compound %in% names(ev$compound_role)) ev$compound_role[[compound]] else "non_dry"
}

#' Every pair of stops in one race (the Python `event_pairs`).
event_pairs <- function(ev, recs, base) {
  out <- list()
  n <- nrow(recs)
  if (n < 2) return(out)
  for (i in 1:(n - 1)) for (j in (i + 1):n) {
    a <- recs[i]; b <- recs[j]
    if (a$driver_ref == b$driver_ref || abs(a$stop_lap - b$stop_lap) > MAX_DELAY) next
    r <- min(a$stop_lap, b$stop_lap) - 1L
    if (r < 1) next
    ta <- lap_time(ev, a$driver_ref, r)
    tb <- lap_time(ev, b$driver_ref, r)
    if (!(is.finite(ta) && is.finite(tb))) next
    if (in_pits_at(ev, a$driver_ref, ta) || in_pits_at(ev, b$driver_ref, tb)) next
    # The car that crossed the line later at the end of the reference lap is behind.
    if (ta > tb) { chaser <- a; leader <- b } else { chaser <- b; leader <- a }
    gap <- abs(ta - tb)
    if (gap == 0 || gap > MAX_GAP_SEC) next
    c <- chaser$driver_ref; l <- leader$driver_ref
    cs <- as.integer(chaser$stop_lap); ls <- as.integer(leader$stop_lap)
    d <- ls - cs
    e <- as.integer(max(chaser$outlap_number, leader$outlap_number))   # comparison lap
    if (other_stop(ev, c, r, e, cs) || other_stop(ev, l, r, e, ls)) next
    fc <- lap_window(ev, c, r, e)
    fl <- lap_window(ev, l, r, e)
    compounds <- c(chaser$old_compound, chaser$new_compound, leader$old_compound, leader$new_compound)
    reason <- exclusion_reason(fc, fl, all(compounds %in% DRY))
    teammates <- as.integer(isTRUE(at(ev$team, c, r) == at(ev$team, l, r)))
    common <- cs + COMMON_OFFSET
    h3_status <- follow_up_status(ev, c, l, e + 1L, e + 3L)
    out[[length(out) + 1]] <- c(base, list(
      battle_id = sprintf("%s:%s:%d:%s:%d", base$event_id, c, cs, l, ls),
      chaser = c, leader = l, chaser_stop_lap = cs, leader_stop_lap = ls, delay = d,
      strategy = strategy_label(d), delay_group = delay_group(d),
      ref_lap = r, comparison_lap = e, common_lap = common,
      teammates = teammates,
      clean_window = as.integer(reason == "none"),
      exclusion_reason = reason,
      sc_in_window = as.integer(fc$sc || fl$sc),
      vsc_in_window = as.integer(fc$vsc || fl$vsc),
      in_core = as.integer(reason == "none" && !teammates && d >= 1 && d <= MAX_DELAY &&
                             gap > 0 && gap <= CORE_MAX_GAP_SEC),
      gap_before_sec = gap,
      signed_gap_comparison_sec = lap_time(ev, c, e) - lap_time(ev, l, e),
      horizon3_status = h3_status,
      success_h0 = ahead_throughout(ev, c, l, e, e),
      success_h3 = if (h3_status == "ok") ahead_throughout(ev, c, l, e, e + 3L) else NA_integer_,
      success_h5 = outcome(ev, c, l, e, 5L, e + 1L),
      success_common_h0 = outcome(ev, c, l, common, 0L, e + 1L),
      success_common_h3 = outcome(ev, c, l, common, 3L, e + 1L),
      chaser_new_compound_role = role_of(ev, chaser$new_compound),
      leader_new_compound_role = role_of(ev, leader$new_compound)
    ))
  }
  out
}

#' Chaser stops where a rival up to 10 s ahead made no stop within three laps either side.
event_no_response <- function(ev, recs, base) {
  out <- list()
  for (i in seq_len(nrow(recs))) {
    a <- recs[i]
    p <- as.integer(a$stop_lap); c <- a$driver_ref
    r <- p - 1L
    if (r < 1 || r > nrow(ev$time) || all(is.na(ev$time[r, ]))) next
    tc <- lap_time(ev, c, r)
    if (!is.finite(tc) || in_pits_at(ev, c, tc)) next
    row <- ev$time[r, ]
    row <- row[names(row) != c & !is.na(row)]
    for (l in names(row)) {
      tl <- row[[l]]
      gap <- tc - tl
      if (!(gap > 0 && gap <= MAX_GAP_SEC) || in_pits_at(ev, l, tl)) next
      s <- ev$stop_laps[[l]]
      if (any(s >= p - MAX_DELAY & s <= p + MAX_DELAY)) next
      later <- sort(s[s > p + MAX_DELAY])
      fc <- lap_window(ev, c, r, a$outlap_number)
      fl <- lap_window(ev, l, r, a$outlap_number)
      clean <- exclusion_reason(fc, fl, a$old_compound %in% DRY && a$new_compound %in% DRY) == "none" &&
        fl$dry_compound
      out[[length(out) + 1]] <- list(
        event_id = base$event_id, year = base$year, split = base$split,
        chaser = c, leader = l, chaser_stop_lap = p, gap_before_sec = gap,
        teammates = as.integer(isTRUE(at(ev$team, c, r) == at(ev$team, l, r))),
        clean_window = as.integer(clean),
        leader_next_stop = if (length(later)) later[1] else NA_integer_,
        leader_no_further_stop = as.integer(length(later) == 0))
    }
  }
  out
}

# ---------------------------------------------------------------- all races

#' Build both tables from the loaded raw data.
build_pairs <- function(raw_data) {
  laps <- raw_data$laps; stops <- raw_data$stops; catalog <- raw_data$catalog
  pairs <- list(); no_resp <- list()
  for (event in sort(unique(laps$event_id))) {
    ev_laps <- laps[event_id == event]
    ev_stops <- stops[event_id == event]
    ev <- make_event(ev_laps, ev_stops)
    recs <- ev_stops[, .(driver_ref, stop_lap, outlap_number, old_compound, new_compound)]
    year <- ev_laps$year[1]
    info <- catalog[event_id == event]
    base <- list(event_id = event, year = year, round = info$round, circuitRef = info$circuitRef,
                 split = split_of(year), era = if (year >= 2022) "post2022" else "pre2022")
    pairs <- c(pairs, event_pairs(ev, recs, base))
    no_resp <- c(no_resp, event_no_response(ev, recs, base))
  }
  pairs <- rbindlist(pairs)
  no_resp <- rbindlist(no_resp)
  train_circuits <- unique(pairs$circuitRef[pairs$split == "train"])
  pairs[, overtaking_imputed := as.integer(!(circuitRef %in% train_circuits))]
  list(pairs = pairs, no_response = no_resp)
}

#' Row counts only (no outcome is summarised, so no held-out outcome is read).
summarise_pairs <- function(pairs, no_resp) {
  core <- pairs[in_core == 1]
  msg("pairs: %d rows in %d races", nrow(pairs), uniqueN(pairs$event_id))
  msg("core cohort: %d pairs in %d races", nrow(core), uniqueN(core$event_id))
  print(core[, .(pairs = .N, races = uniqueN(event_id)), keyby = split])
  msg("no_response: %d rows", nrow(no_resp))
}

#' The core-scope counts of analysis/coverage (core_scope_*.csv), from the core
#' cohort: pairs, races and circuits by season role, delays by role, pairs per circuit.
#' (The rest of the coverage audit was a planning tool run before the pipeline
#' existed, with its own pair reconstruction; it is not repeated in R.)
coverage_counts <- function(pairs, out = file.path(R_OUT, "coverage")) {
  dir.create(out, recursive = TRUE, showWarnings = FALSE)
  core <- pairs[in_core == 1]
  core[, role := c(train = "train_2018_2023", tune = "tune_2024", test = "test_2025", transfer = "transfer_2026")[split]]
  write_table(core[, .(pairs = .N, races = uniqueN(event_id), circuits = uniqueN(circuitRef)), keyby = .(split = role)],
              file.path(out, "core_scope_races_by_split.csv"))
  d <- dcast(core[, .N, by = .(split = role, delay)], split ~ delay, value.var = "N", fill = 0L)
  d[, total := rowSums(.SD), .SDcols = -1]
  d <- rbind(d, d[, c(list(split = "total"), lapply(.SD, sum)), .SDcols = -1])
  write_table(d, file.path(out, "core_scope_delay_by_split.csv"))
  n <- core[, .N, by = circuitRef]$N
  q <- quantile(n, c(0.25, 0.5, 0.75), type = 7)
  write_table(data.table(statistic = c("count", "mean", "std", "min", "25%", "50%", "75%", "max"),
                         pairs_per_circuit = np_round(c(length(n), mean(n), sd(n), min(n), q, max(n)), 1)),
              file.path(out, "core_scope_pairs_per_circuit.csv"))
}

#' Step 1: write R/output/derived/pairs.csv and no_response.csv.
run_pairs <- function(raw) {
  raw_data <- load_raw(raw)
  built <- build_pairs(raw_data)
  pairs <- to_contract(built$pairs, "pairs")
  setorder(pairs, event_id, chaser_stop_lap, battle_id)
  no_resp <- to_contract(built$no_response, "no_response")
  setorder(no_resp, event_id, chaser_stop_lap, chaser, leader)
  write_table(pairs, file.path(R_DERIVED, "pairs.csv"))
  write_table(no_resp, file.path(R_DERIVED, "no_response.csv"))
  summarise_pairs(pairs, no_resp)
  coverage_counts(pairs)
  invisible(list(pairs = pairs, no_response = no_resp))
}

if (sys.nframe() == 0) {
  args <- commandArgs(trailingOnly = TRUE)
  if (length(args) != 1) stop("usage: Rscript R/01_pairs.R <path to F1_Pit_Wall_2018_2026>")
  run_pairs(args[1])
}
