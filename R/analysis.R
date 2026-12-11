# analysis.R: the whole undercut analysis in R, from the raw race data to every result.
#
#     Rscript R/analysis.R <path to F1_Pit_Wall_2018_2026>
#
# Rebuilds everything in R/output/ and the Pit Wall data in R/pitwall/data/, then checks
# every R table against the committed Python one. A clean run with R_CORES=3 takes about
# 40 minutes, most of it whole-race bootstrap refits; set R_CORES to change the number of
# processes (results do not depend on it, because every random draw is made before
# fitting). The raw folder is never committed (CLAUDE.md); pass its path.
#
# This file is the R translation of the Python analysis (DECISIONS D-017). Until #85 it
# was fourteen files (R/setup.R, R/01_pairs.R ... R/13_car_driver.R, R/run_all.R and
# R/pitwall/build_data.R); each is now a section below, in the order the run uses them,
# with its code unchanged. Sourcing this file only defines the functions; the run at the
# bottom starts only under Rscript. Other R files: R/dashboard/app.R and visuals.R (the
# Shiny dashboard), R/tests.R (every check) and R/undercut_window_analysis.Rmd (the
# notebook).
#
# Holdout rules (DECISIONS D-017): read_pairs() blanks every 2025 and 2026 outcome as
# it reads the file, and every 2024 outcome except in step 9. No step scores 2025 or
# 2026; step 10 reads the saved locked results and checks their hashes. Step 12 copies
# each 2025 battle's recorded result next to its own id for the Pit Wall's Reveal only
# (D-020) and computes no rate or score from it.

# ======================================================================================
# Setup: packages, paths, definitions and holdout-safe loading
# (until #85 this was R/setup.R)
# ======================================================================================

# setup.R: packages, paths, constants and helpers shared by every R step.
#
# The R code reproduces the Python analysis in this repository (DECISIONS D-017).
# It is a translation, not a redesign: every definition below matches the Python
# file named next to it, and R/tests.R checks the R results against the
# committed Python ones.

suppressPackageStartupMessages({
  library(data.table)  # fast CSV reading and grouped summaries
})

# ---------------------------------------------------------------- paths

#' The project root: the first folder at or above `start` that holds R/analysis.R.
find_root <- function(start = getwd()) {
  dir <- normalizePath(start, mustWork = TRUE)
  repeat {
    if (file.exists(file.path(dir, "R", "analysis.R"))) return(dir)
    parent <- dirname(dir)
    if (parent == dir) stop("Cannot find the project root (no R/analysis.R above ", start, ")")
    dir <- parent
  }
}

ROOT <- find_root()
R_OUT <- file.path(ROOT, "R", "output")          # everything the R code writes
R_DERIVED <- file.path(R_OUT, "derived")         # R's own copies of the handoff tables
SCHEMA <- file.path(ROOT, "contracts", "schema.csv")

#' The saved locked 2025 and 2026 results (run once, never rerun). In the repository they
#' are in evaluation/locked_results; in the lean submission copy, in locked_results/.
locked_dir <- function(root = ROOT) {
  repo <- file.path(root, "evaluation", "locked_results")
  if (dir.exists(repo)) repo else file.path(root, "locked_results")
}
LOCKED_DIR <- locked_dir()
# The Python reference copies (data/derived and the other Python outputs) exist only in
# the repository. Without them the R code skips its R-against-Python checks.
HAVE_PYTHON <- file.exists(file.path(ROOT, "data", "derived", "pairs.csv"))

#' contracts/schema.csv, or the copy below when the repository's contracts folder is not
#' there (the lean submission copy). tests.R checks that the two are identical.
read_schema <- function() {
  if (file.exists(SCHEMA)) fread(SCHEMA, colClasses = "character")
  else fread(text = SCHEMA_COPY, colClasses = "character")
}
SCHEMA_COPY <- r"---(table,column,type,unit,allowed,role,description
pairs,battle_id,str,,"{event_id}:{chaser}:{chaser_stop_lap}:{leader}:{leader_stop_lap}",id,Unique key for one pit-cycle pair. Same format as the coverage audit and the 354-row export.
pairs,event_id,str,,YYYY_RR,id,Race key. Year and zero-padded round.
pairs,year,int,,2018-2026,id,Season.
pairs,round,int,,1-24,id,Round within the season.
pairs,circuitRef,str,,,id,Circuit key from completed_race_catalog.csv.
pairs,split,enum,,train|tune|test|transfer,id,Season split: train 2018-2023; tune 2024; test 2025 (locked); transfer 2026.
pairs,chaser,str,,,id,Driver ref of the car behind at the end of ref_lap.
pairs,leader,str,,,id,Driver ref of the car ahead at the end of ref_lap (the rival).
pairs,chaser_stop_lap,int,lap,,cycle,Lap on which the chaser entered the pits.
pairs,leader_stop_lap,int,lap,,cycle,Lap on which the leader entered the pits.
pairs,delay,int,lap,-3..3,cycle,leader_stop_lap minus chaser_stop_lap. Positive: chaser stopped first (undercut; this is the rival's delay). 0: same lap. Negative: leader stopped first.
pairs,strategy,enum,,chaser_first_d1|chaser_first_d2|chaser_first_d3|same_lap|leader_first_d1|leader_first_d2|leader_first_d3,cycle,Label for delay. Same labels as the coverage audit.
pairs,delay_group,enum,,d1|d23|same_lap|leader_first,cycle,Grouping used by the model and the locked test. d23 pools delays 2 and 3.
pairs,ref_lap,int,lap,,cycle,Lap before the first of the two stops. All decision-time features are measured at the end of this lap.
pairs,comparison_lap,int,lap,,cycle,The later of the two out-laps. Immediate success is judged at the end of this lap.
pairs,common_lap,int,lap,,cycle,chaser_stop_lap + 4: the out-lap after the latest possible rival stop (delay 3). Used whenever different delays are compared.
pairs,teammates,bool01,,0|1,cohort,1 if both drivers are on the same team. Excluded from the core cohort; kept for the sensitivity check.
pairs,clean_window,bool01,,0|1,cohort,"1 if every lap ref_lap..comparison_lap is green, dry, fully timed, on dry compounds, with no extra stop by either driver."
pairs,exclusion_reason,enum,,none|non_green|wet|timing|non_dry_compound|incomplete,cohort,First reason the window is not clean. none when clean_window = 1.
pairs,sc_in_window,bool01,,0|1,cohort,Safety car at any point ref_lap..comparison_lap (extension 4).
pairs,vsc_in_window,bool01,,0|1,cohort,Virtual safety car at any point ref_lap..comparison_lap (extension 4).
pairs,in_core,bool01,,0|1,cohort,"1 if clean_window = 1, teammates = 0, delay in 1..3 and 0 < gap_before_sec <= 6. The primary model is fitted only on these rows."
pairs,gap_before_sec,float,s,0-10,feature,Chaser crossing time minus leader crossing time at the end of ref_lap. Always positive (the chaser is behind).
pairs,chaser_tyre_age,int,lap,,feature,Chaser tyre age at ref_lap (TyreLife).
pairs,leader_tyre_age,int,lap,,feature,Leader tyre age at ref_lap.
pairs,tyre_age_diff,int,lap,,feature,chaser_tyre_age minus leader_tyre_age. Positive: the chaser's tyres are older.
pairs,cars_between_at_ref,int,cars,0-19,feature,Cars crossing the line between the two drivers at the end of ref_lap.
pairs,circuit_pitlane_median_sec,float,s,10-60,feature,"Median matched pit-lane time at the circuit, from training seasons only. A circuit first raced after 2023 uses the median of its first race."
pairs,rejoin_traffic_cars,int,cars,0-19,feature,"Cars (rival excluded) projected at the end of ref_lap to be up to 2.0 s ahead of the first stopper after the stop: their next line crossing (last crossing plus last lap time) falls between P - 2 s and P s after the first stopper's crossing, P = circuit_pitlane_median_sec. See DECISIONS D-006."
pairs,overtaking_difficulty,float,passes per car-lap,0-1,feature,"Green-flag on-track position changes per car-lap at the circuit, excluding pit in and out laps, from training seasons only."
pairs,overtaking_imputed,bool01,,0|1,feature,1 if the circuit has no training-season races and overtaking_difficulty is the training-season median over all circuits.
pairs,era,enum,,pre2022|post2022,feature,Car regulation era. post2022 covers 2022 onwards.
pairs,recent_pace_diff_sec,float,s,-20-20,feature,"Chaser minus leader median lap time over laps ref_lap-2..ref_lap, green accurate undeleted non-pit laps only; NA unless both have 2 such laps. Positive: the chaser has been slower. See DECISIONS D-010."
pairs,track_temp_c,float,deg C,0-70,feature,Track temperature on the chaser's ref_lap (TrackTemp; the archived observation when missing). See DECISIONS D-010.
pairs,first_stopper_pitlane_sec,float,s,10-60,extension,Pit-lane time of whichever driver stopped first (extension 1). Measured after the decision.
pairs,first_stopper_pitlane_excess_sec,float,s,,extension,first_stopper_pitlane_sec minus the race median pit-lane time (extension 1).
pairs,chaser_new_compound_role,enum,,softest|middle|hardest|softer|harder|only|non_dry,extension,Compound fitted by the chaser relative to the compounds used at that event (extension 3).
pairs,leader_new_compound_role,enum,,softest|middle|hardest|softer|harder|only|non_dry,extension,Same for the leader (extension 2).
pairs,signed_gap_comparison_sec,float,s,,outcome,Chaser crossing time minus leader crossing time at the end of comparison_lap. Negative means the chaser is ahead.
pairs,horizon3_status,enum,,ok|stop|neutralised|wet|retired|missing_timing,outcome,"Why the 3-lap follow-up is or is not available. Anything other than ok makes success_h3 missing, never 0."
pairs,success_h0,bool01,,0|1|NA,outcome,Chaser ahead at the end of comparison_lap.
pairs,success_h3,bool01,,0|1|NA,outcome,PRIMARY OUTCOME. Chaser ahead at every lap boundary comparison_lap..comparison_lap+3. NA when horizon3_status is not ok.
pairs,success_h5,bool01,,0|1|NA,outcome,Same over 5 laps. Secondary.
pairs,success_common_h0,bool01,,0|1|NA,outcome,Chaser ahead at the end of common_lap. Use this when comparing delays.
pairs,success_common_h3,bool01,,0|1|NA,outcome,Chaser ahead at every lap boundary common_lap..common_lap+3.
no_response,event_id,str,,YYYY_RR,id,Race key.
no_response,year,int,,2018-2026,id,Season.
no_response,split,enum,,train|tune|test|transfer,id,Season split as in pairs.
no_response,chaser,str,,,id,Driver who stopped.
no_response,leader,str,,,id,Rival up to 10 s ahead at the end of the lap before the stop.
no_response,chaser_stop_lap,int,lap,,cycle,Chaser's stop lap.
no_response,gap_before_sec,float,s,0-10,feature,Gap at the end of chaser_stop_lap - 1.
no_response,teammates,bool01,,0|1,cohort,Same team.
no_response,clean_window,bool01,,0|1,cohort,Clean from chaser_stop_lap - 1 to the chaser's out-lap.
no_response,leader_next_stop,int,lap,,outcome,The leader's next stop after chaser_stop_lap + 3. NA if none.
no_response,leader_no_further_stop,bool01,,0|1,outcome,1 if the leader never stopped again.
predictions,battle_id,str,,,id,Key into pairs.
predictions,model_id,str,,,id,"Model name and version, for example baseline_gap_v1 or primary_v1."
predictions,outcome,enum,,success_h3|success_h0|success_h5|success_common_h3,id,Which outcome the probability is for.
predictions,fitted_on,enum,,train|train+tune|train+tune+test,id,Which splits the model was fitted on.
predictions,split,enum,,train|tune|test|transfer,id,Split of the predicted row.
predictions,p_success,float,probability,0-1,prediction,Predicted probability of success.
window_grid,model_id,str,,,id,Model name and version.
window_grid,outcome,enum,,success_h3|success_h0|success_h5|success_common_h3,id,Outcome.
window_grid,delay_group,enum,,d1|d23,id,Rival delay group.
window_grid,gap_sec,float,s,0-6,id,"Starting gap, in steps of 0.1 s from 0.1 to 6.0. Other features are held at their training-season medians."
window_grid,p_success,float,probability,0-1,prediction,Point estimate.
window_grid,p_lo,float,probability,0-1,prediction,Lower 95% race-bootstrap bound. NA until evaluation fills it.
window_grid,p_hi,float,probability,0-1,prediction,Upper 95% race-bootstrap bound. NA until evaluation fills it.
)---"
dir.create(R_DERIVED, recursive = TRUE, showWarnings = FALSE)

# ---------------------------------------------------------------- definitions
# pipeline/build_pairs.py and contracts/README.md

MAX_DELAY <- 3          # stops at most three laps apart form a pair
MAX_GAP_SEC <- 10       # pairs are built up to a 10 s gap ...
CORE_MAX_GAP_SEC <- 6   # ... and the core cohort keeps gaps up to 6 s
COMMON_OFFSET <- MAX_DELAY + 1   # common lap = chaser's stop lap + 4
DRY <- c("SOFT", "MEDIUM", "HARD", "SUPERSOFT", "ULTRASOFT", "HYPERSOFT", "SUPERHARD")
HARDNESS <- c("HYPERSOFT", "ULTRASOFT", "SUPERSOFT", "SOFT", "MEDIUM", "HARD", "SUPERHARD")
LAST_TRAIN_YEAR <- 2023

#' Season role, fixed in advance (DECISIONS D-003).
split_of <- function(year) {
  ifelse(year <= 2023, "train", ifelse(year == 2024, "tune", ifelse(year == 2025, "test", "transfer")))
}

#' Strategy label from the delay (leader's stop lap minus chaser's).
strategy_label <- function(d) {
  ifelse(d > 0, paste0("chaser_first_d", d),
         ifelse(d == 0, "same_lap", paste0("leader_first_d", -d)))
}

#' Delay group: one lap, two to three laps, same lap or leader first.
delay_group <- function(d) {
  ifelse(d == 1, "d1", ifelse(d > 1, "d23", ifelse(d == 0, "same_lap", "leader_first")))
}

# ---------------------------------------------------------------- holdout-safe loading

OUTCOME_COLS <- c("signed_gap_comparison_sec", "horizon3_status", "success_h0", "success_h3",
                  "success_h5", "success_common_h0", "success_common_h3")

#' Read a pairs table for analysis.
#'
#' The 2025 (test) and 2026 (transfer) outcomes were scored once by the locked runs
#' and must not be read again (CLAUDE.md holdout rules, D-017). This loader blanks
#' every outcome column on those rows as it reads the file, so no later R code can
#' compute a rate, score or plot from them. 2024 (tune) outcomes are kept only when
#' `keep_tune = TRUE`, which only the held-out step (issue #61, label `holdout`) uses.
read_pairs <- function(path = file.path(R_DERIVED, "pairs.csv"), keep_tune = FALSE) {
  p <- fread(path, na.strings = "NA", colClasses = list(character = c("battle_id", "event_id")))
  if (!all(c("year", "split") %in% names(p)) || anyNA(p$year) || anyNA(p$split) ||
      any(!p$year %in% 2018:2026) || any(p$split != split_of(p$year)))
    stop("Invalid year or season split; refusing to load outcomes.")
  locked <- p$split %in% c("test", "transfer") | (!keep_tune & p$split == "tune")
  for (col in intersect(OUTCOME_COLS, names(p))) p[locked, (col) := NA]
  p[]
}

# ---------------------------------------------------------------- output helpers

#' Write a table the way the Python pipeline does: NA for missing, no row names.
write_table <- function(df, path) {
  fwrite(df, path, na = "NA")
  invisible(path)
}

#' Round like numpy and pandas: scale, round half to even, scale back.
#' (R's round(x, 3) can differ from numpy on values a hair from a tie.)
np_round <- function(x, digits = 0) round(x * 10^digits) / 10^digits

#' Order and type columns as in contracts/schema.csv (pipeline/build_pairs.py to_contract).
#' Integers and 0/1 flags are rounded to whole numbers; floats to 3 decimals.
to_contract <- function(df, table_name) {
  schema <- read_schema()
  spec <- schema[schema[["table"]] == table_name, ]   # (a bare `table` would mean the column)
  df <- as.data.frame(df)
  out <- data.frame(row.names = seq_len(nrow(df)))
  for (i in seq_len(nrow(spec))) {
    name <- spec$column[i]
    kind <- spec$type[i]
    v <- if (name %in% names(df)) df[[name]] else rep(NA, nrow(df))
    if (kind %in% c("int", "bool01")) v <- as.integer(round(as.numeric(v)))
    else if (kind == "float") v <- np_round(as.numeric(v), 3)
    out[[name]] <- v
  }
  as.data.table(out)
}

msg <- function(...) cat(sprintf(...), "\n", sep = "")

#' lapply over several processes where the system allows it (R_CORES, default all
#' cores but one). Used only for bootstrap draws, which are drawn before any fitting,
#' so the number of processes never changes a result.
CORES <- as.integer(Sys.getenv("R_CORES", max(1L, parallel::detectCores() - 1L)))
par_lapply <- function(X, FUN, cores = CORES) {
  if (cores > 1 && .Platform$OS.type == "unix") parallel::mclapply(X, FUN, mc.cores = cores, mc.preschedule = TRUE)
  else lapply(X, FUN)
}

# ======================================================================================
# Step 1: pairs and no-response records from the raw laps
# (until #85 this was R/01_pairs.R)
# ======================================================================================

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

# ======================================================================================
# Step 2: decision-time features
# (until #85 this was R/02_features.R)
# ======================================================================================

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

# ======================================================================================
# Step 3a: the models (random-intercept logistic regression)
# (until #85 this was R/03_model.R)
# ======================================================================================

# 03_model.R: the window models and how they are fitted.
#
# R translation of models/core.py (issue #11). Two kinds of model:
#   * the gap-only baseline: a natural cubic spline in the starting gap (3 degrees
#     of freedom) in a plain logistic regression;
#   * random-intercept logistic regressions (primary_v1, the 2024 candidates and
#     final_v1): the same spline, a shift and a gap slope for two-to-three-lap
#     delays, standardised decision-time features, and a normal intercept for each
#     race.
#
# The random-intercept models are fitted by maximum likelihood, integrating over the
# race intercept with 25-node Gauss-Hermite quadrature, exactly as the Python does.
# Predictions are for a new race: p = E_z[ logistic(x'b + sigma z) ], z ~ N(0, 1).
# Everything a model learns from data (spline knots, centring and scaling, the value
# used for a missing feature) is learnt from the rows it is fitted on, so the race
# bootstrap can refit it on any resample. 04_window.R cross-checks the final model
# against lme4::glmer, which uses adaptive quadrature.


# ---------------------------------------------------------------- quadrature

#' Nodes and weights for E[f(z)], z ~ N(0, 1), by the Golub-Welsch method for the
#' probabilists' Hermite polynomials (numpy's hermegauss). Weights sum to one.
gauss_hermite <- function(n) {
  jacobi <- matrix(0, n, n)
  off <- sqrt(seq_len(n - 1))
  jacobi[cbind(1:(n - 1), 2:n)] <- off
  jacobi[cbind(2:n, 1:(n - 1))] <- off
  e <- eigen(jacobi, symmetric = TRUE)
  ord <- order(e$values)
  w <- e$vectors[1, ord]^2
  list(z = e$values[ord], w = w / sum(w))
}
GH <- gauss_hermite(25)

# ---------------------------------------------------------------- spline

#' df + 1 knots at evenly spaced quantiles of x (the ends are the minimum and maximum).
natural_spline_knots <- function(x, df = 3) unname(quantile(x, seq(0, 1, length.out = df + 1), type = 7))

#' Natural cubic spline basis without intercept (Hastie, Tibshirani and Friedman,
#' eq. 5.4-5.5): x, then K - 2 curved terms; linear beyond the end knots.
natural_spline_basis <- function(x, knots) {
  K <- length(knots)
  d <- function(j) (pmax(x - knots[j], 0)^3 - pmax(x - knots[K], 0)^3) / (knots[K] - knots[j])
  cols <- list(x)
  for (j in seq_len(K - 2)) cols[[j + 1]] <- d(j) - d(K - 1)
  do.call(cbind, cols)
}

# ---------------------------------------------------------------- model specifications

PRIMARY_FEATURES <- c("tyre_age_diff", "circuit_pitlane_median_sec", "rejoin_traffic_cars",
                      "cars_between_at_ref", "overtaking_difficulty")

spec <- function(id, numeric = character(0), delay_terms = FALSE, era = FALSE, random_intercept = FALSE) {
  list(model_id = id, numeric = numeric, delay_terms = delay_terms, era = era,
       random_intercept = random_intercept, spline_df = 3)
}

SPECS <- list(
  baseline_gap_v1 = spec("baseline_gap_v1"),
  primary_v1 = spec("primary_v1", PRIMARY_FEATURES, delay_terms = TRUE, random_intercept = TRUE),
  # 2024 candidates (issue #14): one extra term each on top of primary_v1.
  primary_era_v1 = spec("primary_era_v1", PRIMARY_FEATURES, TRUE, era = TRUE, random_intercept = TRUE),
  primary_pace_v1 = spec("primary_pace_v1", c(PRIMARY_FEATURES, "recent_pace_diff_sec"), TRUE, random_intercept = TRUE),
  primary_temp_v1 = spec("primary_temp_v1", c(PRIMARY_FEATURES, "track_temp_c"), TRUE, random_intercept = TRUE),
  # The model chosen on 2024 by the pre-written rule (DECISIONS D-010).
  final_v1 = spec("final_v1", c(PRIMARY_FEATURES, "recent_pace_diff_sec", "track_temp_c"), TRUE,
                  random_intercept = TRUE)
)

# ---------------------------------------------------------------- design matrix

#' Learn the design (knots, centring, scaling, imputation values) from fitting rows.
learn_design <- function(sp, rows) {
  gap <- as.numeric(rows$gap_before_sec)
  d <- list(spec = sp, knots = natural_spline_knots(gap, sp$spline_df), centre = list(),
            scale = list(), impute = list())
  for (col in sp$numeric) {
    v <- suppressWarnings(as.numeric(rows[[col]]))
    d$impute[[col]] <- median(v, na.rm = TRUE)        # a missing value takes the median
    v[is.na(v)] <- d$impute[[col]]
    d$centre[[col]] <- mean(v)
    s <- sd(v)
    d$scale[[col]] <- if (is.na(s) || s == 0) 1 else s
  }
  d$centre$gap <- mean(gap)
  d$names <- c("intercept", paste0("gap_ns", seq_len(sp$spline_df)),
               if (sp$delay_terms) c("d23", "d23_x_gap"),
               if (sp$era) "post2022",
               if (length(sp$numeric)) paste0(sp$numeric, "_z"))
  d
}

#' Design matrix for any rows, using a learnt design.
design_matrix <- function(d, rows) {
  sp <- d$spec
  gap <- as.numeric(rows$gap_before_sec)
  basis <- natural_spline_basis(gap, d$knots)
  # Fixed rescaling so the optimiser sees columns of similar size (as in the Python).
  basis <- sweep(basis, 2, c(3, rep(10, ncol(basis) - 1)), "/")
  X <- cbind(1, basis)
  if (sp$delay_terms) {
    d23 <- as.numeric(rows$delay_group == "d23")
    X <- cbind(X, d23, d23 * (gap - d$centre$gap))
  }
  if (sp$era) X <- cbind(X, as.numeric(rows$era == "post2022"))
  for (col in sp$numeric) {
    v <- suppressWarnings(as.numeric(rows[[col]]))
    v[is.na(v)] <- d$impute[[col]]
    X <- cbind(X, (v - d$centre[[col]]) / d$scale[[col]])
  }
  dimnames(X) <- list(NULL, d$names)
  X
}

# ---------------------------------------------------------------- likelihoods

#' Negative log-likelihood and gradient of a plain logistic regression.
negll_glm <- function(beta, X, y) {
  eta <- drop(X %*% beta)
  ll <- y * plogis(eta, log.p = TRUE) + (1 - y) * plogis(-eta, log.p = TRUE)
  list(value = -sum(ll), gradient = -drop(crossprod(X, y - plogis(eta))))
}

#' Negative log-likelihood and gradient of the random-intercept logistic regression,
#' integrating each race's intercept out with Gauss-Hermite quadrature.
#' theta = (beta, log sigma); `groups` are race indices 1..G.
negll_glmm <- function(theta, X, y, groups, n_groups) {
  k <- length(theta)
  beta <- theta[-k]; sigma <- exp(theta[k])
  eta <- outer(drop(X %*% beta), sigma * GH$z, "+")                  # pairs x nodes
  ll_i <- y * plogis(eta, log.p = TRUE) + (1 - y) * plogis(-eta, log.p = TRUE)
  ll_g <- rowsum(ll_i, groups, reorder = TRUE)                       # races x nodes
  a <- sweep(ll_g, 2, log(GH$w), "+")
  m <- apply(a, 1, max)
  lse <- m + log(rowSums(exp(a - m)))                                # log-likelihood per race
  post <- exp(a - lse)                                               # posterior weight of each node
  resid <- y - plogis(eta)
  w_i <- post[groups, , drop = FALSE]
  g_beta <- crossprod(X, rowSums(w_i * resid))
  g_ls <- sum(w_i * resid * rep(GH$z, each = nrow(resid))) * sigma
  list(value = -sum(lse), gradient = -c(drop(g_beta), g_ls))
}

numeric_hessian <- function(f, x, eps = 1e-5) {
  k <- length(x)
  H <- matrix(0, k, k)
  for (i in seq_len(k)) {
    e <- rep(0, k); e[i] <- eps
    H[, i] <- (f(x + e)$gradient - f(x - e)$gradient) / (2 * eps)
  }
  (H + t(H)) / 2
}

# ---------------------------------------------------------------- fitting

#' Fit a model to the rows with a known outcome. Returns the estimates, their
#' covariance, the log-likelihood and the learnt design.
fit_model <- function(sp, rows, outcome) {
  known <- !is.na(rows[[outcome]])
  rows <- rows[known]
  y <- as.numeric(rows[[outcome]])
  if (length(unique(y)) < 2) stop("Need both outcome classes to fit.")
  d <- learn_design(sp, rows)
  X <- design_matrix(d, rows)
  if (sp$random_intercept) {
    groups <- match(rows$event_id, unique(rows$event_id))
    f <- function(t) negll_glmm(t, X, y, groups, max(groups))
    start <- c(rep(0, ncol(X)), log(0.5))
  } else {
    f <- function(t) negll_glm(t, X, y)
    start <- rep(0, ncol(X))
  }
  opt <- optim(start, function(t) f(t)$value, function(t) f(t)$gradient, method = "BFGS",
               control = list(maxit = 5000, reltol = 1e-14))
  theta <- opt$par
  # Polish with Newton steps so the optimum does not depend on the optimiser's tolerance.
  for (i in 1:20) {
    g <- f(theta)$gradient
    if (max(abs(g)) < 1e-9) break
    step <- tryCatch(solve(numeric_hessian(f, theta), g), error = function(e) NULL)
    if (is.null(step) || !all(is.finite(step))) break
    if (f(theta - step)$value > f(theta)$value + 1e-10) break
    theta <- theta - step
  }
  converged <- is.finite(f(theta)$value) && max(abs(f(theta)$gradient)) < 1e-3
  if (sp$random_intercept && !converged) {
    # On an odd bootstrap resample the race SD can run off to infinity; retry with it
    # bounded to [0.00005, 20], which leaves interior optima unchanged (as in Python).
    lower <- c(rep(-Inf, ncol(X)), log(5e-5)); upper <- c(rep(Inf, ncol(X)), log(20))
    opt <- optim(start, function(t) f(t)$value, function(t) f(t)$gradient, method = "L-BFGS-B",
                 lower = lower, upper = upper, control = list(maxit = 5000, factr = 10))
    theta <- opt$par
    converged <- is.finite(f(theta)$value) && max(abs(f(theta)$gradient)) < 1e-3
  }
  cov <- tryCatch(solve(numeric_hessian(f, theta)), error = function(e) NULL)
  k <- ncol(X)
  sigma <- if (sp$random_intercept) exp(theta[k + 1]) else 0
  if (sigma < 1e-4) sigma <- 0
  list(spec = sp, design = d, beta = setNames(theta[1:k], d$names), sigma = sigma, cov = cov,
       loglik = -f(theta)$value, n = nrow(rows), races = length(unique(rows$event_id)),
       converged = converged)
}

#' Probability of success for a new race (the race intercept integrated out).
predict_model <- function(m, rows) {
  eta <- drop(design_matrix(m$design, rows) %*% m$beta)
  if (m$sigma <= 0) return(plogis(eta))
  drop(plogis(outer(eta, m$sigma * GH$z, "+")) %*% GH$w)
}

#' Coefficient table: estimate and standard error per term, plus the race SD.
model_coefficients <- function(m) {
  k <- length(m$beta)
  se <- if (is.null(m$cov)) rep(NA_real_, k) else sqrt(diag(m$cov))[1:k]
  out <- data.table(term = names(m$beta), estimate = unname(m$beta), std_error = se)
  if (m$spec$random_intercept) out <- rbind(out, data.table(term = "race_sd", estimate = m$sigma, std_error = NA_real_))
  out
}

# ======================================================================================
# Step 3b: model fits and the training window
# (until #85 this was R/04_window.R)
# ======================================================================================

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

# ======================================================================================
# Step 4: whole-race bootstrap of the window
# (until #85 this was R/05_bootstrap.R)
# ======================================================================================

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
    entry_point = c("Rscript", "R/analysis.R"), r_version = R.version.string,
    window_grid_md5 = unname(tools::md5sum(path))),
    file.path(dir, "run.json"), auto_unbox = TRUE, pretty = TRUE)
  msg("app window grid: %d rows in %s", nrow(grids), path)
  invisible(grids)
}

# ======================================================================================
# Step 5: training-season sensitivity checks
# (until #85 this was R/06_sensitivity.R)
# ======================================================================================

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

#' extreme_predictions.csv from R's own frozen 2018-2024 refit (when the Python copy is absent).
write_extreme_predictions <- function(pairs = read_pairs()) {
  frozen <- fread(file.path(R_OUT, "frozen", "predictions.csv"), colClasses = list(character = "battle_id"))
  write_table(extreme_predictions(pairs, training_core(pairs), frozen), file.path(SENS_OUT, "extreme_predictions.csv"))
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
  # Uses the frozen Python predictions when they are there; otherwise step 9 writes this
  # file from R's own frozen refit (write_extreme_predictions).
  if (HAVE_PYTHON) {
    frozen <- fread(file.path(ROOT, "data", "derived", "frozen", "predictions.csv"),
                    colClasses = list(character = "battle_id"))
    write_table(extreme_predictions(pairs, train, frozen), file.path(SENS_OUT, "extreme_predictions.csv"))
  }
  print(aw$crossings[, .(outcome, delay_group, threshold, curve, crossing_gap_sec = round(crossing_gap_sec, 2),
                         lo_sec = round(lo_sec, 2), hi_sec = round(hi_sec, 2))])
  invisible(list(averaged = aw, horizon = h, season_cv = cv, shifts = cs))
}

# ======================================================================================
# Step 6: observed rates by gap and extensions 1 to 4
# (until #85 this was R/07_extensions.R)
# ======================================================================================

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

# ======================================================================================
# Step 6b: extension 8, car and driver strength
# (until #85 this was R/13_car_driver.R)
# ======================================================================================

# 13_car_driver.R: extension 8, car and driver strength (issue #66).
#
#     Rscript R/analysis.R <path to F1_Pit_Wall_2018_2026>   (step 6b)
#
# R translation of analysis/extensions/car_driver/strength.py and analyze.py.
#
# Question: does the strength of the two cars, or of the two drivers, change the chance
# that an undercut sticks once the final model's features are known? And which way of
# measuring strength works without looking at future races?
#
# Every measure uses only races before the one predicted (training seasons 2018-2023),
# and enters a pair as chaser minus leader, so a negative value means the chaser's car
# (or the chaser, against their own teammate) has been the faster one:
#   car_pace5      mean over the team's last 5 races of its better driver's median clean
#                  lap, as % slower than the race's fastest driver (carried across seasons);
#   car_pace5_era  the same, restarted at the 2022 rule change (the headline measure);
#   car_grid5(_era) the team's mean grid slot over its last 5 races (a stand-in for
#                  qualifying, which the raw snapshot does not have; includes penalties);
#   champ_rank     constructor rank on race points so far this season (round 1: last
#                  season's final rank);
#   drv_tm_pace10, drv_tm_grid10  the driver's median gap to their teammate over their
#                  last 10 races (at least 3), in clean-lap pace (%) or grid slots.
#
# Results (R/output/extensions/car_driver/):
#   team_race.csv, driver_race.csv  the measures for every team and driver per race;
#   pair_features.csv  the measures for each core training pair (no outcomes);
#   cv_scores.csv      leave-one-season-out log loss of final_v1 plus each measure,
#                      and the paired difference with a whole-race bootstrap range;
#   coefficients.csv   each measure's coefficient per training SD (all training pairs);
#   crossings.csv      where the window closes when the chaser's car is equal, 0.5%
#                      faster or 0.5% slower (assumption-based);
#   observed_by_band.csv  observed success by car-pace and driver-pace band (descriptive);
#   context.csv        the median car-pace gap in undercut pairs against any two teams;
#   window_by_car.csv  the window curves behind the figure; and R/output/figures/car_driver.png.
# No 2024-2026 outcome is read, and final_v1 is unchanged. Point values agree with the
# Python ones; the bootstrap ranges use R's random numbers (seed 355), so they agree
# only up to resampling noise (DECISIONS D-018).


CD_OUT <- file.path(R_OUT, "extensions", "car_driver")
CD_LINEAGE <- c(force_india = "aston_martin", racing_point = "aston_martin", sauber = "alfa",
                toro_rosso = "alphatauri", renault = "alpine")
CD_CAR <- c("car_pace5_era", "car_pace5", "car_grid5_era", "car_grid5", "champ_rank")
CD_DRIVER <- c("drv_tm_pace10", "drv_tm_grid10")
CD_MEASURES <- c(CD_CAR, CD_DRIVER)
CD_OUTCOMES <- c("success_h3", "success_common_h3")
CD_HEADLINE <- "d_car_pace5_era"
CD_LAST_SEASON <- 2023
CD_DRY <- c("SOFT", "MEDIUM", "HARD", "SUPERSOFT", "ULTRASOFT", "HYPERSOFT", "SUPERHARD")   # as pipeline/build_pairs.py

# ---------------------------------------------------------------- per-race inputs

#' Grid, points and team for every driver in every 2018-2023 race.
cd_results <- function(raw) {
  files <- sort(Sys.glob(file.path(raw, "sessions", "*", "results.csv")))
  files <- files[as.integer(substr(basename(dirname(files)), 1, 4)) <= CD_LAST_SEASON]
  res <- rbindlist(lapply(files, function(f) {
    r <- fread(f, select = c("DriverId", "TeamId", "GridPosition", "Points"), na.strings = c("", "NA"))
    r[, event_id := basename(dirname(f))]
  }))
  res[, year := as.integer(substr(event_id, 1, 4))]
  res[, team := ifelse(TeamId %in% names(CD_LINEAGE), CD_LINEAGE[TeamId], TeamId)]
  g <- suppressWarnings(as.numeric(res$GridPosition))
  res[, grid := ifelse(is.na(g) | g <= 0, 20, g)]          # a pit-lane start counts as the back of the grid
  res[, points := { p <- suppressWarnings(as.numeric(Points)); ifelse(is.na(p), 0, p) }]
  res[, .(event_id, year, DriverId, team, grid, points)]
}

#' Each driver's median clean lap per race, as % slower than the race's fastest driver.
cd_driver_pace <- function(raw) {
  cols <- c("year", "round", "DriverId", "LapTime_sec", "TrackStatus", "IsAccurate",
            "PitInTime_sec", "PitOutTime_sec", "Deleted", "Compound")
  laps <- fread(file.path(raw, "all_laps_enriched.csv"), select = cols, na.strings = c("", "NA"),
                colClasses = list(character = c("TrackStatus", "IsAccurate", "Deleted")))
  laps <- laps[year <= CD_LAST_SEASON]
  laps[, event_id := sprintf("%d_%02d", year, as.integer(round))]
  ok <- laps[TrackStatus %in% "1" & IsAccurate %in% c("True", "TRUE") & !(Deleted %in% c("True", "TRUE")) &
               is.na(PitInTime_sec) & is.na(PitOutTime_sec) & !is.na(LapTime_sec) &
               Compound %in% CD_DRY, .(event_id, DriverId, LapTime_sec)]
  ok[, race_median := median(LapTime_sec), by = .(event_id, DriverId)]
  ok <- ok[LapTime_sec <= 1.07 * race_median]               # drop laps lost to traffic or damage
  pace <- ok[, .(median_lap = median(LapTime_sec), clean_laps = .N), by = .(event_id, DriverId)]
  pace <- pace[clean_laps >= 10]
  pace[, pace_pct := 100 * (median_lap / min(median_lap) - 1), by = event_id]
  pace
}

#' For each row: `stat` of the last n non-missing values of `col` for the same `key`
#' in strictly earlier races (column k gives the race order). With `same_era`, only
#' earlier races of the same rule era count.
cd_rolling_prior <- function(dt, key, col, n, stat = mean, min_n = 1, same_era = FALSE) {
  out <- rep(NA_real_, nrow(dt))
  for (idx in split(seq_len(nrow(dt)), dt[[key]])) {
    idx <- idx[order(dt$k[idx])]
    hist_v <- c(); hist_era <- c()
    for (i in idx) {
      era <- dt$year[i] >= 2022
      keep <- !is.na(hist_v) & (!same_era | hist_era == era)
      v <- tail(hist_v[keep], n)
      if (length(v) >= min_n) out[i] <- stat(v)
      hist_v <- c(hist_v, dt[[col]][i]); hist_era <- c(hist_era, era)
    }
  }
  out
}

#' Team-per-race and driver-per-race measures (strength.py build).
cd_measures <- function(raw) {
  res <- cd_results(raw)
  pace <- cd_driver_pace(raw)
  events <- sort(unique(res$event_id))
  res[, k := match(event_id, events) - 1L]
  res <- merge(res, pace[, .(event_id, DriverId, clean_laps, pace_pct)], by = c("event_id", "DriverId"), all.x = TRUE)

  team <- res[, .(team_grid = mean(grid),
                  team_pace = if (all(is.na(pace_pct))) NA_real_ else min(pace_pct, na.rm = TRUE),
                  team_points = sum(points)), by = .(event_id, k, year, team)]
  set(team, j = "car_grid5", value = cd_rolling_prior(team, "team", "team_grid", 5))
  set(team, j = "car_grid5_era", value = cd_rolling_prior(team, "team", "team_grid", 5, same_era = TRUE))
  set(team, j = "car_pace5", value = cd_rolling_prior(team, "team", "team_pace", 5))
  set(team, j = "car_pace5_era", value = cd_rolling_prior(team, "team", "team_pace", 5, same_era = TRUE))
  setorder(team, team, k)
  team[, points_before := cumsum(team_points) - team_points, by = .(team, year)]
  team[, champ_rank := frank(-points_before, ties.method = "average"), by = event_id]
  final <- team[, .(team_points = sum(team_points)), by = .(year, team)]
  final[, prev_final_rank := frank(-team_points, ties.method = "average"), by = year]
  final[, year := year + 1L]
  team <- merge(team, final[, .(year, team, prev_final_rank)], by = c("year", "team"), all.x = TRUE)
  team[, first := k == min(k), by = year]
  team[first == TRUE, champ_rank := prev_final_rank]      # NA in the first race of 2018 and for a new team
  team[, c("first", "prev_final_rank") := NULL]
  setorder(team, k, team)
  setcolorder(team, c("event_id", "k", "year", "team", "team_grid", "team_pace", "team_points",
                      "car_grid5", "car_grid5_era", "car_pace5", "car_pace5_era", "points_before", "champ_rank"))

  res[, n_cars := .N, by = .(event_id, team)]
  res[, tm_grid_gap := ifelse(n_cars > 1, grid - (sum(grid) - grid) / (n_cars - 1), NA_real_), by = .(event_id, team)]
  res[, n_pace := sum(!is.na(pace_pct)), by = .(event_id, team)]
  res[, tm_pace_gap := ifelse(!is.na(pace_pct) & n_pace > 1,
                              pace_pct - (sum(pace_pct, na.rm = TRUE) - pace_pct) / (n_pace - 1), NA_real_),
      by = .(event_id, team)]
  set(res, j = "drv_tm_grid10", value = cd_rolling_prior(res, "DriverId", "tm_grid_gap", 10, median, min_n = 3))
  set(res, j = "drv_tm_pace10", value = cd_rolling_prior(res, "DriverId", "tm_pace_gap", 10, median, min_n = 3))
  setorder(res, k, DriverId)
  driver <- res[, .(event_id, k, year, DriverId, team, grid, points, clean_laps, pace_pct, tm_grid_gap,
                    tm_pace_gap, drv_tm_grid10, drv_tm_pace10)]
  list(team = team, driver = driver)
}

# ---------------------------------------------------------------- pair features and models

#' The measures for each core training pair, chaser minus leader.
cd_pair_features <- function(train, team, driver) {
  per_driver <- merge(driver[, c("event_id", "DriverId", "team", CD_DRIVER), with = FALSE],
                      team[, c("event_id", "team", CD_CAR), with = FALSE], by = c("event_id", "team"), all.x = TRUE)
  out <- train[, .(battle_id, event_id, year, chaser, leader)]
  for (side in c("chaser", "leader")) {
    s <- copy(per_driver)
    setnames(s, c("DriverId", "team", CD_MEASURES), c(side, paste0(side, "_team"), paste0(side, "_", CD_MEASURES)))
    out <- merge(out, s, by = c("event_id", side), all.x = TRUE, sort = FALSE)
  }
  for (m in CD_MEASURES) set(out, j = paste0("d_", m), value = out[[paste0("chaser_", m)]] - out[[paste0("leader_", m)]])
  out
}

cd_specs <- function() {
  base <- SPECS$final_v1
  out <- list(final_v1 = base)
  for (m in CD_MEASURES) {
    id <- paste0("final_v1 + d_", m)
    out[[id]] <- spec(id, c(base$numeric, paste0("d_", m)), TRUE, random_intercept = TRUE)
  }
  id <- "final_v1 + d_car_pace5_era + d_drv_tm_pace10"
  out[[id]] <- spec(id, c(base$numeric, "d_car_pace5_era", "d_drv_tm_pace10"), TRUE, random_intercept = TRUE)
  out
}

cd_log_loss <- function(y, q) { q <- pmin(pmax(q, 1e-15), 1 - 1e-15); -(y * log(q) + (1 - y) * log(1 - q)) }

#' Leave-one-season-out log loss for each model, and the paired difference from final_v1
#' with a whole-race bootstrap range (multinomial race weights).
cd_cross_validate <- function(train, specs, resamples = 2000, seed = 355) {
  rbindlist(lapply(CD_OUTCOMES, function(outcome) {
    d <- train[!is.na(train[[outcome]])]
    y <- as.numeric(d[[outcome]])
    pred <- lapply(specs, function(sp) {
      q <- rep(NA_real_, nrow(d))
      for (yr in sort(unique(d$year))) {
        held <- d$year == yr
        q[held] <- predict_model(fit_model(sp, d[!held], outcome), d[held])
      }
      q
    })
    races <- sort(unique(d$event_id))
    race_of <- match(d$event_id, races)
    set.seed(seed)
    W <- t(rmultinom(resamples, length(races), rep(1 / length(races), length(races))))
    n_per_race <- tabulate(race_of, length(races))
    losses <- lapply(pred, function(q) cd_log_loss(y, q))
    rbindlist(lapply(names(specs), function(m) {
      diff <- losses[[m]] - losses$final_v1
      boot <- drop(W %*% vapply(split(diff, factor(race_of, seq_along(races))), sum, numeric(1))) / drop(W %*% n_per_race)
      data.table(outcome = outcome, model = m, pairs = nrow(d), races = length(races), log_loss = mean(losses[[m]]),
                 minus_final_v1 = mean(diff), diff_lo = q025(boot), diff_hi = q975(boot),
                 resamples = resamples, seed = seed)
    }))
  }))
}

#' Each measure's coefficient (per training SD) when added to final_v1, all training pairs.
cd_coefficients <- function(train, specs) {
  rbindlist(lapply(CD_OUTCOMES, function(outcome) {
    d <- train[!is.na(train[[outcome]])]
    rbindlist(lapply(names(specs), function(m) {
      sp <- specs[[m]]
      co <- model_coefficients(fit_model(sp, d, outcome))
      race_sd <- co[term == "race_sd", estimate]
      terms <- grep("^d_", sp$numeric, value = TRUE)
      if (!length(terms)) return(data.table(outcome = outcome, model = m, term = "none", race_sd = race_sd))
      rbindlist(lapply(terms, function(t) {
        r <- co[term == paste0(t, "_z")]
        data.table(outcome = outcome, model = m, term = t, race_sd = race_sd, estimate_per_sd = r$estimate,
                   std_error = r$std_error, z = r$estimate / r$std_error, training_sd = sd(d[[t]], na.rm = TRUE))
      }))
    }), fill = TRUE)
  }), fill = TRUE)
}

#' Where the window closes when the chaser's car is equal, 0.5% faster or 0.5% slower
#' (final_v1 + car_pace5_era, other features at the training medians).
cd_crossings <- function(train, specs) {
  sp <- specs[[paste0("final_v1 + ", CD_HEADLINE)]]
  scenarios <- list(list("cars equal", 0), list("chaser car 0.5% faster", -0.5), list("chaser car 0.5% slower", 0.5))
  rbindlist(lapply(CD_OUTCOMES, function(outcome) {
    d <- train[!is.na(train[[outcome]])]
    m <- fit_model(sp, d, outcome)
    rbindlist(lapply(scenarios, function(sc) rbindlist(lapply(c("d1", "d23"), function(g) {
      support <- d$gap_before_sec[d$delay_group == g]
      grid <- GAPS[GAPS >= min(support) & GAPS <= max(support)]
      prof <- grid_profile(d, grid, g)
      prof[[CD_HEADLINE]] <- sc[[2]]
      p <- predict_model(m, prof)
      rbindlist(lapply(THRESHOLDS, function(thr) {
        cs <- crossing_status(grid, p, thr)
        data.table(outcome = outcome, scenario = sc[[1]], d_car_pace5_era = sc[[2]], delay_group = g, threshold = thr,
                   crossing_gap_sec = cs$x, status = cs$status, p_at_1s = approx(grid, p, 1)$y,
                   p_at_2s = approx(grid, p, 2)$y)
      }))
    }))))
  }))
}

cd_wilson <- function(k, n, z = 1.959963984540054) {
  if (n == 0) return(c(NA_real_, NA_real_))
  p <- k / n
  centre <- (p + z^2 / (2 * n)) / (1 + z^2 / n)
  half <- z * sqrt(p * (1 - p) / n + z^2 / (4 * n^2)) / (1 + z^2 / n)
  c(centre - half, centre + half)
}

#' Observed success by car-pace and driver-pace band (descriptive, Wilson intervals).
cd_observed <- function(train) {
  bands <- list(list("d_car_pace5_era", 0.3, c("chaser car faster by more than 0.3%", "within 0.3%",
                                               "chaser car slower by more than 0.3%")),
                list("d_drv_tm_pace10", 0.2, c("chaser beats teammate by 0.2% more", "within 0.2%",
                                               "chaser 0.2% worse against teammate")))
  rbindlist(lapply(CD_OUTCOMES, function(outcome) {
    d <- train[!is.na(train[[outcome]])]
    rbindlist(lapply(bands, function(b) {
      v <- d[[b[[1]]]]; cut <- b[[2]]
      masks <- list(!is.na(v) & v < -cut, !is.na(v) & v >= -cut & v <= cut, !is.na(v) & v > cut)
      rows <- rbindlist(lapply(1:3, function(j) {
        y <- d[[outcome]][masks[[j]]]
        k <- sum(y); n <- length(y); ci <- cd_wilson(k, n)
        data.table(outcome = outcome, measure = b[[1]], band = b[[3]][j], pairs = n,
                   races = uniqueN(d$event_id[masks[[j]]]), successes = k, rate = if (n) k / n else NA_real_,
                   wilson_lo = ci[1], wilson_hi = ci[2])
      }))
      rbind(rows, data.table(outcome = outcome, measure = b[[1]], band = "missing", pairs = sum(is.na(v))), fill = TRUE)
    }))
  }))
}

#' How far apart the two cars of an undercut pair are, against two teams of the same
#' race picked at random (car_pace5_era, every ordered pair of teams).
cd_context <- function(team, train) {
  every <- unlist(lapply(split(team$car_pace5_era, team$event_id), function(v) {
    v <- v[!is.na(v)]; d <- abs(outer(v, v, "-")); d[row(d) != col(d)]
  }), use.names = FALSE)
  pairs <- abs(train[[CD_HEADLINE]]); pairs <- pairs[!is.na(pairs)]
  data.table(comparison = c("undercut pairs (core, training)", "any two teams in the same race"),
             pairs = c(length(pairs), length(every)), median_abs_gap_pct = c(median(pairs), median(every)))
}

# ---------------------------------------------------------------- figure

#' The window at the training medians when the chaser's car is equal, 0.5% faster or
#' 0.5% slower (common lap, one-lap response), for the figure.
cd_window_curves <- function(train, specs, outcome = "success_common_h3") {
  d <- train[!is.na(train[[outcome]])]
  m <- fit_model(specs[[paste0("final_v1 + ", CD_HEADLINE)]], d, outcome)
  rbindlist(lapply(c("d1", "d23"), function(g) {
    support <- d$gap_before_sec[d$delay_group == g]
    grid <- GAPS[GAPS >= min(support) & GAPS <= max(support)]
    rbindlist(lapply(c(-0.5, 0, 0.5), function(v) {
      prof <- grid_profile(d, grid, g)
      prof[[CD_HEADLINE]] <- v
      data.table(outcome = outcome, delay_group = g, d_car_pace5_era = v, gap_sec = grid,
                 p_success = predict_model(m, prof))
    }))
  }))
}

#' Two panels: observed success by car-pace band, and the window as the car gap changes.
fig_car_driver <- function() {
  suppressPackageStartupMessages(library(patchwork))   # a | b below; step 11 loads it too, but this step runs first
  obs <- rd(CD_OUT, "observed_by_band.csv")[outcome == "success_common_h3" & measure == "d_car_pace5_era" & band != "missing"]
  obs[, label := factor(c("Chaser's car\nfaster", "Within\n0.3%", "Chaser's car\nslower")[match(band, unique(band))],
                        levels = c("Chaser's car\nfaster", "Within\n0.3%", "Chaser's car\nslower"))]
  a <- ggplot(obs, aes(label, rate)) +
    geom_col(fill = BAR, width = 0.6) +
    geom_linerange(aes(ymin = wilson_lo, ymax = wilson_hi), colour = INK2, linewidth = 0.5) +
    geom_text(aes(y = wilson_hi, label = sprintf("%s\n%d of %d", pct(rate), successes, pairs)),
              vjust = -0.25, size = 2.8, colour = INK2, lineheight = 0.9) +
    scale_y_continuous(limits = c(0, 0.6), breaks = seq(0, 0.6, 0.2), labels = pct, expand = expansion(mult = c(0, 0))) +
    labs(title = "Observed, all undercuts", x = "Car race pace over the last five races (0.3% \u2248 0.3 s a lap)",
         y = "Undercut held (common lap + 3)") + theme_report()
  cur <- rd(CD_OUT, "window_by_car.csv")[delay_group == "d1"]
  cur[, scenario := factor(d_car_pace5_era, levels = c(-0.5, 0, 0.5),
                           labels = c("Chaser's car 0.5% faster", "Cars equal", "Chaser's car 0.5% slower"))]
  b <- ggplot(cur, aes(gap_sec, p_success, colour = scenario, linetype = scenario)) +
    geom_hline(yintercept = c(0.25, 0.5), colour = "#7b8490", linetype = "dotted", linewidth = 0.4) +
    geom_line(linewidth = 0.8) +
    scale_colour_manual(values = c(FINAL, INK2, BASE)) +
    scale_linetype_manual(values = c("solid", "dashed", "solid")) +
    scale_x_continuous(limits = c(0, 6), breaks = 0:6) +
    scale_y_continuous(limits = c(0, 1), breaks = seq(0, 1, 0.2), labels = pct) +
    labs(title = "Model, rival answers after one lap", x = "Starting gap (s)", y = "Chance the undercut holds") +
    theme_report()
  p <- (a | b) + plot_annotation(title = "Car strength and the undercut | 2018\u20132023 training races",
                                 theme = theme(plot.title = element_text(size = 12, colour = INK)))
  save_fig(p, "car_driver.png", 10, 4.4)
}

run_car_driver <- function(raw, pairs = read_pairs()) {
  dir.create(CD_OUT, recursive = TRUE, showWarnings = FALSE)
  ms <- cd_measures(raw)
  write_table(ms$team, file.path(CD_OUT, "team_race.csv"))
  write_table(ms$driver, file.path(CD_OUT, "driver_race.csv"))
  train <- training_core(pairs)
  stopifnot(all(train$year >= 2018 & train$year <= 2023))
  feats <- cd_pair_features(train, ms$team, ms$driver)
  stopifnot(nrow(feats) == nrow(train))
  write_table(feats[, c("battle_id", "event_id", "chaser", "leader", "chaser_team", "leader_team",
                        paste0("d_", CD_MEASURES)), with = FALSE], file.path(CD_OUT, "pair_features.csv"))
  train <- merge(train, feats[, c("battle_id", paste0("d_", CD_MEASURES)), with = FALSE], by = "battle_id",
                 all.x = TRUE, sort = FALSE)
  specs <- cd_specs()
  cv <- cd_cross_validate(train, specs)
  write_table(cv, file.path(CD_OUT, "cv_scores.csv"))
  write_table(cd_coefficients(train, specs), file.path(CD_OUT, "coefficients.csv"))
  write_table(cd_crossings(train, specs), file.path(CD_OUT, "crossings.csv"))
  write_table(cd_observed(train), file.path(CD_OUT, "observed_by_band.csv"))
  write_table(cd_context(ms$team, train), file.path(CD_OUT, "context.csv"))
  write_table(cd_window_curves(train, specs), file.path(CD_OUT, "window_by_car.csv"))
  fig_car_driver()
  msg("extension 8: %d core training pairs in %d races; results in %s", nrow(train), uniqueN(train$event_id), CD_OUT)
  invisible(cv)
}

# ======================================================================================
# Step 7: checks that need the raw laps
# (until #85 this was R/08_raw_checks.R)
# ======================================================================================

# 08_raw_checks.R: checks that need the raw snapshot.
#
# R translation of analysis/sensitivity/raw_checks.py. Pass the raw folder's path:
#     Rscript R/analysis.R <F1_Pit_Wall_2018_2026>   (step 7)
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

# ======================================================================================
# Step 8: Monte Carlo simulation
# (until #85 this was R/11_simulate.R)
# ======================================================================================

# 11_simulate.R: Monte Carlo pit cycles and one-cycle replays (extension 6).
#
# R translation of models/simulate.py and the numbers behind models/simulation_figures.py
# (issue #24). Status: assumption-based, training seasons 2018-2023 only.
#
# The model is final_v1 plus the first stopper's pit-lane excess (the extension 1
# fit), on the core training pairs, common-lap outcome. One simulated pit cycle for
# gap g, delay group d and extra pit time e:
#   1. draw the coefficients and race SD from the normal approximation at the fit
#      (parameter uncertainty);
#   2. draw a real training pit cycle and keep its other decision-time features;
#   3. draw a race effect z ~ N(0, 1) and set p = logistic(x'b + sigma z);
#   4. draw the outcome as Bernoulli(p).
# The same random numbers are used for every scenario, so the surface is smooth.
#
# The draws use R's random numbers, so rates agree with the Python ones up to Monte
# Carlo noise (about 0.8 points at 4,000 draws); the fitted model is identical.


SIM_OUT <- file.path(R_OUT, "simulation")
SIM_EXCESS <- "first_stopper_pitlane_excess_sec"
SIM_GAPS <- round((1:24) * 0.25, 2)
SIM_EXTRA <- round((0:10) * 0.5, 1)
SIM_STATUS <- "assumption-based (training seasons 2018-2023)"
# The eight real training cycles the Python run picked for the replay page (its seed 7),
# kept by id so both versions show the same races. The report's worked example is the
# 2021 United States Grand Prix cycle.
REPLAY_IDS <- c("2023_01:gasly:25:tsunoda:26", "2021_15:tsunoda:13:mazepin:14", "2021_10:vettel:18:latifi:19",
                "2023_13:ocon:43:albon:44", "2021_17:max_verstappen:10:hamilton:13", "2022_20:albon:38:gasly:40",
                "2023_13:kevin_magnussen:35:zhou:37", "2019_15:raikkonen:15:kevin_magnussen:18")
REPORT_REPLAY <- "2021_17:max_verstappen:10:hamilton:13"

sim_training <- function(pairs = read_pairs()) {
  train <- copy(pairs[split == "train" & in_core == 1])
  stopifnot(nrow(train) > 0, all(train$split == "train"))
  set(train, j = SIM_EXCESS, value = pmin(pmax(train[[SIM_EXCESS]], -2), 10))
  train
}

sim_model <- function(train, outcome = "success_common_h3") {
  sp <- SPECS$final_v1; sp$model_id <- "final_v1+excess"; sp$numeric <- c(sp$numeric, SIM_EXCESS)
  m <- fit_model(sp, train, outcome)
  stopifnot(m$converged)
  m
}

#' Coefficient and race-SD draws from the normal approximation at the fit.
param_draws <- function(m, n) {
  theta <- c(m$beta, log(max(m$sigma, 1e-4)))
  cov <- (m$cov + t(m$cov)) / 2
  e <- eigen(cov, symmetric = TRUE)
  cov <- e$vectors %*% diag(pmax(e$values, 1e-10)) %*% t(e$vectors)
  U <- chol(cov)                                   # cov = t(U) %*% U
  draws <- sweep(matrix(rnorm(n * length(theta)), n) %*% U, 2, theta, "+")
  list(B = draws[, -ncol(draws), drop = FALSE], S = exp(draws[, ncol(draws)]), theta = theta, chol = t(U))
}

#' Standardised non-scenario features of every training pit cycle.
context_matrix <- function(m, train) {
  cols <- setdiff(m$design$spec$numeric, SIM_EXCESS)
  ctx <- sapply(cols, function(c) {
    v <- as.numeric(train[[c]]); v[is.na(v)] <- m$design$impute[[c]]
    (v - m$design$centre[[c]]) / m$design$scale[[c]]
  })
  list(ctx = ctx, cols = cols)
}

#' Design rows for one scenario across all training contexts.
scenario_rows <- function(m, gap, group, excess, ctx) {
  prof <- data.table(gap_before_sec = rep(gap, nrow(ctx$ctx)), delay_group = group)
  for (c in m$design$spec$numeric) set(prof, j = c, value = 0)
  X <- design_matrix(m$design, prof)
  for (c in ctx$cols) X[, paste0(c, "_z")] <- ctx$ctx[, c]
  X[, paste0(SIM_EXCESS, "_z")] <- (excess - m$design$centre[[SIM_EXCESS]]) / m$design$scale[[SIM_EXCESS]]
  X
}

simulate_cell <- function(Xc, draws, ctx_idx, z, u) {
  p <- plogis(rowSums(Xc[ctx_idx, , drop = FALSE] * draws$B) + draws$S * z)
  list(p = p, y = u < p)
}

run_simulation <- function(pairs = read_pairs(), outcome = "success_common_h3", n = 4000, seed = 20261122) {
  dir.create(SIM_OUT, recursive = TRUE, showWarnings = FALSE)
  set.seed(seed)
  train <- sim_training(pairs)
  m <- sim_model(train, outcome)
  ctx <- context_matrix(m, train)
  base_excess <- median(train[[SIM_EXCESS]], na.rm = TRUE)
  draws <- param_draws(m, n)
  ctx_idx <- sample.int(nrow(ctx$ctx), n, replace = TRUE)
  z <- rnorm(n); u <- runif(n)
  grid <- rbindlist(lapply(c("d1", "d23"), function(g) rbindlist(lapply(SIM_GAPS, function(gap) rbindlist(lapply(SIM_EXTRA, function(extra) {
    r <- simulate_cell(scenario_rows(m, gap, g, min(base_excess + extra, 10), ctx), draws, ctx_idx, z, u)
    q <- quantile(r$p, c(0.05, 0.25, 0.5, 0.75, 0.95), type = 7)
    data.table(delay_group = g, gap_sec = gap, extra_pit_sec = extra, success_rate = mean(r$y), mean_p = mean(r$p),
               p05 = q[[1]], p25 = q[[2]], p50 = q[[3]], p75 = q[[4]], p95 = q[[5]], share_favoured = mean(r$p > 0.5))
  }))))))
  num <- names(grid)[vapply(grid, is.numeric, TRUE)]
  grid[, (num) := lapply(.SD, np_round, 4), .SDcols = num][, `:=`(draws = n, status = SIM_STATUS)]
  # Season check: every training pit cycle replayed with its own gap, delay and excess.
  obs <- train[!is.na(get(outcome))]
  reps <- 200
  Xo <- design_matrix(m$design, obs)
  idx <- sample.int(n, reps, replace = TRUE)
  ev <- match(obs$event_id, unique(obs$event_id))
  race_z <- matrix(rnorm(max(ev) * reps), max(ev))[ev, , drop = FALSE]
  eta <- Xo %*% t(draws$B[idx, , drop = FALSE]) + sweep(race_z, 2, draws$S[idx], "*")
  sim_y <- matrix(runif(length(eta)), nrow(eta)) < plogis(eta)
  obs[, band := cut(gap_before_sec, 0:6, labels = c("0-1", "1-2", "2-3", "3-4", "4-5", "5-6"))]
  check <- rbindlist(lapply(split(seq_len(nrow(obs)), list(obs$delay_group, obs$band), drop = TRUE, sep = "|"), function(i) {
    rates <- colMeans(sim_y[i, , drop = FALSE])
    data.table(delay_group = obs$delay_group[i[1]], gap_band = as.character(obs$band[i[1]]), pairs = length(i),
               observed_rate = mean(obs[[outcome]][i]), simulated_rate = mean(rates),
               sim_lo = quantile(rates, 0.05, names = FALSE), sim_hi = quantile(rates, 0.95, names = FALSE))
  }))
  setorder(check, delay_group, gap_band)
  num <- c("observed_rate", "simulated_rate", "sim_lo", "sim_hi")
  check[, (num) := lapply(.SD, np_round, 4), .SDcols = num][, status := "in-sample check, training seasons 2018-2023"]
  # Replays: the chosen real cycles with the model's chance before the stop.
  rep_rows <- obs[match(REPLAY_IDS, battle_id)]
  replays <- rep_rows[, .(battle_id, year, round, circuit = circuitRef, chaser, leader, chaser_stop_lap, leader_stop_lap,
                          delay, delay_group, gap_before_sec, pitlane_median_sec = circuit_pitlane_median_sec,
                          excess_sec = get(SIM_EXCESS), signed_gap_comparison_sec, outcome = get(outcome),
                          model_p = predict_model(m, rep_rows))]
  write_table(grid, file.path(SIM_OUT, "scenario_grid.csv"))
  write_table(check, file.path(SIM_OUT, "season_check.csv"))
  write_table(replays, file.path(SIM_OUT, "replays.csv"))
  jsonlite::write_json(list(model = m$spec$model_id, outcome = outcome, fitted_on = "train", pairs = m$n, races = m$races,
                            draws_per_scenario = n, scenarios = nrow(grid), seed = seed, median_excess_train = base_excess,
                            race_sd = m$sigma, status = SIM_STATUS),
                       file.path(SIM_OUT, "run.json"), auto_unbox = TRUE, pretty = TRUE, digits = NA)
  msg("simulation: %d pairs, %d races, race SD %.3f; %d scenarios x %d draws", m$n, m$races, m$sigma, nrow(grid), n)
  invisible(list(model = m, train = train, grid = grid, check = check, replays = replays))
}

#' The report's 500-cycle illustration at 1 s and 3 s, one-lap response, normal stop.
monte_carlo_500 <- function(m, train, gaps = c(1, 3), group = "d1", n = 500, seed = 355) {
  set.seed(seed)
  ctx <- context_matrix(m, train)
  excess <- median(train[[SIM_EXCESS]], na.rm = TRUE)
  draws <- param_draws(m, n)
  ctx_idx <- sample.int(nrow(ctx$ctx), n, replace = TRUE)
  z <- rnorm(n); u <- runif(n)
  setNames(lapply(gaps, function(gap) simulate_cell(scenario_rows(m, gap, group, excess, ctx), draws, ctx_idx, z, u)),
           format(gaps, nsmall = 1))
}

#' The chaser's lead (s, positive = chaser ahead) at the end of each lap of one
#' training race, from the raw lap times.
recorded_lead <- function(raw, rec) {
  stopifnot(rec$year >= 2018, rec$year <= 2023)
  laps <- fread(file.path(raw, "all_laps_enriched.csv"), select = c("year", "round", "DriverId", "LapNumber", "Time_sec"),
                colClasses = list(character = "DriverId"))
  laps <- laps[year == rec$year & round == rec$round & DriverId %in% c(rec$chaser, rec$leader)]
  w <- dcast(laps, LapNumber ~ DriverId, value.var = "Time_sec")
  data.table(lap = as.integer(w$LapNumber), lead_sec = w[[rec$leader]] - w[[rec$chaser]])
}

# ======================================================================================
# Step 9: the 2024 selection and the 2018-2024 freeze refit
# (until #85 this was R/09_tune_freeze.R)
# ======================================================================================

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
#     window, never a score. Step 10 checks these predictions against the
#     committed data/derived/frozen/predictions.csv.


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

# ======================================================================================
# Step 10: the locked 2025 and 2026 results, read from the saved files
# (until #85 this was R/10_locked.R)
# ======================================================================================

# 10_locked.R: the 2025 and 2026 results, read from the saved locked runs.
#
# The locked 2025 test (issue #19) and the 2026 transfer check (issue #20) ran once,
# in Python, on 27 November 2026, from predictions frozen before any 2025 or 2026
# outcome was read. They must not run again (CLAUDE.md, DECISIONS D-017). So this
# step computes no score. It:
#   1. checks that every saved locked file still has the SHA-256 hash its receipt
#      recorded, and that the receipt's inputs are the committed pairs and frozen files;
#   2. checks that the R refit on 2018-2024 (step 9) gives the same
#      predictions for every core pair as the frozen Python file, so the saved scores
#      are also the R model's scores (predictions only; no outcome is read);
#   3. copies the saved scores into one table for the R figures and report.


LOCKED_OUT <- file.path(R_OUT, "locked")
FROZEN_DIR <- file.path(ROOT, "data", "derived", "frozen")

sha256_file <- function(path) digest::digest(file = path, algo = "sha256")

#' Hash check of one locked run against its receipt.
verify_receipt <- function(split) {
  receipt <- jsonlite::fromJSON(file.path(ROOT, "evaluation", "locked_receipts", paste0(split, ".json")))
  inputs <- c(pairs_sha256 = file.path(ROOT, "data", "derived", "pairs.csv"),
              predictions_sha256 = file.path(FROZEN_DIR, "predictions.csv"),
              window_grid_sha256 = file.path(FROZEN_DIR, "window_grid.csv"))
  rows <- c(
    lapply(names(inputs), function(k) data.table(split = split, file = sub(paste0(ROOT, "/"), "", inputs[[k]]),
                                                 recorded = receipt$input_hashes[[k]], now = sha256_file(inputs[[k]]))),
    lapply(names(receipt$outputs_sha256), function(f) data.table(split = split,
      file = file.path("evaluation", "locked_results", split, f), recorded = receipt$outputs_sha256[[f]],
      now = sha256_file(file.path(LOCKED_DIR, split, f)))))
  out <- rbindlist(rows)[, unchanged := recorded == now]
  out[, .(split, file, status = receipt$status, run_utc = receipt$started_utc, unchanged)]
}

#' R's 2018-2024 predictions against the frozen Python ones (no outcome involved).
compare_frozen_predictions <- function(r_path = file.path(R_OUT, "frozen", "predictions.csv")) {
  r <- fread(r_path, colClasses = list(character = "battle_id"))
  py <- fread(file.path(FROZEN_DIR, "predictions.csv"), colClasses = list(character = "battle_id"))
  m <- merge(r, py, by = c("battle_id", "model_id", "outcome"), suffixes = c("_r", "_py"))
  stopifnot(nrow(m) == nrow(py), nrow(m) == nrow(r), all(m$split_r == m$split_py))
  m[, .(rows = .N, identical_to_6_decimals = sum(abs(p_success_r - p_success_py) < 5e-7),
        largest_difference = max(abs(p_success_r - p_success_py))), keyby = .(split = split_r, model_id, outcome)]
}

#' The saved held-out scores, as one table.
locked_scores <- function() {
  rbindlist(lapply(c("test", "transfer"), function(s) {
    metrics <- fread(file.path(LOCKED_DIR, s, "metrics.csv"))
    ints <- fread(file.path(LOCKED_DIR, s, "metric_intervals.csv"))[metric == "log_loss_minus_baseline",
                                                                     .(model_id, outcome, ll_diff_lo = p_lo, ll_diff_hi = p_hi)]
    merge(metrics, ints, by = c("model_id", "outcome"))[, source := file.path("evaluation", "locked_results", s, "metrics.csv")]
  }))
}

run_locked <- function() {
  dir.create(LOCKED_OUT, recursive = TRUE, showWarnings = FALSE)
  if (HAVE_PYTHON) {   # the receipts and the frozen Python predictions are repository-only
    hashes <- rbind(verify_receipt("test"), verify_receipt("transfer"))
    write_table(hashes, file.path(LOCKED_OUT, "receipt_check.csv"))
    msg("locked runs: %d of %d recorded files unchanged since the single run", sum(hashes$unchanged), nrow(hashes))
  }
  if (HAVE_PYTHON && file.exists(file.path(R_OUT, "frozen", "predictions.csv"))) {
    same <- compare_frozen_predictions()
    write_table(same, file.path(LOCKED_OUT, "frozen_predictions_check.csv"))
    msg("R refit on 2018-2024: %d of %d frozen predictions identical to 6 decimals (largest difference %.1e)",
        sum(same$identical_to_6_decimals), sum(same$rows), max(same$largest_difference))
  }
  scores <- locked_scores()
  write_table(scores, file.path(LOCKED_OUT, "heldout_scores.csv"))
  invisible(scores)
}

# ======================================================================================
# Step 11: figures
# (until #85 this was R/12_figures.R)
# ======================================================================================

# 12_figures.R: every figure in the report, drawn with ggplot2 from the R results.
#
# R versions of report/figures/make_report_figures.py, figures/plot_windows.py,
# the plots in analysis/sensitivity/window_checks.py and models/simulation_figures.py.
# Each figure reads only result tables written by the earlier R steps, the saved
# locked results and (for the one-cycle replay) the raw lap times of one 2021 race.
# No outcome of 2024-2026 is read here: held-out panels use the saved scores.
#
# Writes PNGs to R/output/figures/.

suppressPackageStartupMessages(library(ggplot2))

FIG_OUT <- file.path(R_OUT, "figures")
INK <- "#1f2328"; INK2 <- "#57606a"; MUTED <- "#8c959f"; GRIDC <- "#e5e7eb"
FINAL <- "#2a78d6"; BASE <- "#eb6834"; D1 <- "#1d5e85"; D23 <- "#a34229"
HELD <- "#2a78d6"; LOST <- "#eb6834"; BAR <- "#9db7d5"
ZONES <- c("#1c5cab", "#6da7ec", "#cde2fb")
GROUP_STYLE <- data.table(delay_group = c("d1", "d23", "same_lap", "leader_first"),
                          label = c("Undercut \u00b7 1 lap", "Undercut \u00b7 2\u20133 laps", "Same-lap stops", "Rival stopped first"),
                          colour = c(D1, D23, "#63518a", "#397653"), shape = c(16, 15, 17, 18))
pct <- function(x) paste0(round(100 * x), "%")

theme_report <- function(base = 10) {
  theme_minimal(base_size = base) +
    theme(panel.grid.minor = element_blank(), panel.grid.major.x = element_blank(),
          panel.grid.major.y = element_line(colour = GRIDC), axis.line = element_line(colour = MUTED, linewidth = 0.3),
          axis.text = element_text(colour = INK2), axis.title = element_text(colour = INK2),
          plot.title = element_text(colour = INK, size = base), plot.title.position = "plot",
          legend.position = "bottom", legend.title = element_blank(), legend.text = element_text(size = base - 2),
          plot.background = element_rect(fill = "white", colour = NA))
}

save_fig <- function(p, name, width, height) {
  dir.create(FIG_OUT, recursive = TRUE, showWarnings = FALSE)
  ggsave(file.path(FIG_OUT, name), p, width = width, height = height, dpi = 200, bg = "white")
  invisible(file.path(FIG_OUT, name))
}

rd <- function(...) fread(file.path(...), encoding = "UTF-8")

# ---------------------------------------------------------------- 1. the window (three panels)

fig_undercut_window <- function() {
  grid <- rd(R_OUT, "training_runs", "common_h3", "window_grid.csv")[model_id == "final_v1"]
  obs <- rd(R_OUT, "extensions", "observed_by_gap.csv")[completed > 0]
  obs <- merge(obs, GROUP_STYLE, by = "delay_group")
  nr <- rd(R_OUT, "extensions", "no_response_counts.csv")
  under <- obs[delay_group %in% c("d1", "d23")]
  lab_n <- obs[, .(n = sum(completed)), by = .(delay_group, label)][, legend := sprintf("%s (n=%d)", label, n)]
  obs <- merge(obs, lab_n[, .(delay_group, legend)], by = "delay_group")
  cols <- setNames(GROUP_STYLE$colour, GROUP_STYLE$delay_group)
  y_pct <- scale_y_continuous(limits = c(0, 1), breaks = seq(0, 1, 0.2), labels = pct)
  a <- ggplot() +
    geom_hline(yintercept = c(0.25, 0.5), colour = "#7b8490", linetype = "dotted", linewidth = 0.4) +
    geom_ribbon(data = grid, aes(gap_sec, ymin = p_lo, ymax = p_hi, fill = delay_group), alpha = 0.15) +
    geom_line(data = grid, aes(gap_sec, p_success, colour = delay_group), linewidth = 0.8) +
    geom_point(data = under, aes(mean_completed_gap_sec, observed_rate, colour = delay_group, shape = delay_group), size = 2) +
    scale_colour_manual(values = cols, labels = c(d1 = "Undercut \u00b7 1 lap", d23 = "Undercut \u00b7 2\u20133 laps")) +
    scale_fill_manual(values = cols, guide = "none") + scale_shape_manual(values = c(d1 = 16, d23 = 15), guide = "none") +
    scale_x_continuous(limits = c(0, 6), breaks = 0:6) + y_pct +
    labs(title = "Undercut window", x = "Starting gap (s)", y = "Stayed ahead at all four boundaries") + theme_report()
  b <- ggplot(obs, aes(mean_completed_gap_sec, observed_rate, colour = legend, shape = legend)) +
    geom_linerange(aes(ymin = p_lo, ymax = p_hi), alpha = 0.5, na.rm = TRUE) + geom_point(size = 2) +
    scale_colour_manual(values = setNames(cols[lab_n$delay_group], lab_n$legend)) +
    scale_shape_manual(values = setNames(GROUP_STYLE$shape[match(lab_n$delay_group, GROUP_STYLE$delay_group)], lab_n$legend)) +
    scale_x_continuous(limits = c(0, 6), breaks = 0:6) + y_pct +
    guides(colour = guide_legend(ncol = 2), shape = guide_legend(ncol = 2)) +
    labs(title = "Observed comparison groups", x = "Starting gap (s)", y = NULL) + theme_report()
  nr[, gap_band := factor(gap_band, levels = gap_band)]
  note <- "Counts only; same-cycle rate and denominator in text"
  c <- ggplot(nr, aes(gap_band, no_response_count)) + geom_col(fill = "#48736a", width = 0.8) +
    geom_text(aes(label = no_response_count), vjust = -0.4, size = 2.8, colour = INK2) +
    scale_y_continuous(expand = expansion(mult = c(0, 0.15))) +
    labs(title = "Rival no response", subtitle = note, x = "Starting gap band (s)", y = "Observed no-response records") +
    theme_report() + theme(plot.subtitle = element_text(colour = INK2, size = 8))
  # Base grid composition lets this standalone figure run without patchwork.
  panels <- lapply(seq_len(3), function(i) grid::grobTree(ggplotGrob(list(a, b, c)[[i]]),
    vp = grid::viewport(x = (i - 0.5) / 3, y = 0.46, width = 1 / 3, height = 0.89)))
  p <- do.call(grid::grobTree, c(panels, list(grid::textGrob(
    "F1 undercut window: 2018\u20132023 training races", x = 0.01, y = 0.99,
    just = c("left", "top"), gp = grid::gpar(fontsize = 13, col = INK)))))
  save_fig(p, "undercut_window.png", 15, 5.9)
}

# ---------------------------------------------------------------- 2. pit-wall zones

fig_window_zones <- function() {
  frozen <- rd(R_OUT, "frozen", "crossing_intervals.csv")[model_id == "final_v1" & outcome == "success_common_h3"]
  train <- rd(R_OUT, "training_runs", "common_h3", "crossing_intervals.csv")[model_id == "final_v1"]
  avg <- rd(R_OUT, "sensitivity", "averaged_crossings.csv")[outcome == "success_common_h3" & curve == "averaged"]
  rows <- data.table(delay_group = c("d23", "d1"), y = c(0, 1), label = c("Rival waits 2\u20133 laps", "Rival waits 1 lap"),
                     colour = c(D23, D1))
  zone_rgb <- t(col2rgb(ZONES)) / 255
  xs <- seq(0, 5, length.out = 600)
  # One colour strip per row: each zone fades into the next across its boundary's 95% range.
  strips <- lapply(seq_len(nrow(rows)), function(i) {
    f <- frozen[delay_group == rows$delay_group[i]]
    w <- function(thr) pmin(pmax((xs - f[threshold == thr, lo_sec]) / (f[threshold == thr, hi_sec] - f[threshold == thr, lo_sec]), 0), 1)
    t50 <- w(0.5); t25 <- w(0.25)
    rgbm <- ((outer(1 - t50, zone_rgb[1, ]) + outer(t50, zone_rgb[2, ])) * (1 - t25)) + outer(t25, zone_rgb[3, ])
    annotation_raster(matrix(rgb(rgbm[, 1], rgbm[, 2], rgbm[, 3]), nrow = 1), xmin = 0, xmax = 5,
                      ymin = rows$y[i] - 0.23, ymax = rows$y[i] + 0.23, interpolate = TRUE)
  })
  marks <- merge(frozen, rows, by = "delay_group")[, yy := y + ifelse(threshold == 0.5, 0.33, 0.47)]
  tr <- merge(train, rows, by = "delay_group"); av <- merge(avg, rows, by = "delay_group")
  key <- data.table(x = 0, y = 0, k = factor(c("Better than even (> 50%)", "Marginal (25\u201350%)", "Long shot (< 25%)"),
                                             levels = c("Better than even (> 50%)", "Marginal (25\u201350%)", "Long shot (< 25%)")))
  p <- ggplot() +
    strips +
    geom_point(data = key, aes(x, y, colour = k), alpha = 0, shape = 15) +
    scale_colour_manual(values = setNames(ZONES, levels(key$k)), guide = guide_legend(override.aes = list(alpha = 1, size = 5))) +
    geom_errorbarh(data = marks, aes(y = yy, xmin = lo_sec, xmax = hi_sec), height = 0.06, colour = INK, linewidth = 0.5) +
    geom_point(data = marks, aes(crossing_gap_sec, yy), colour = INK, size = 1.6) +
    geom_text(data = marks, aes(hi_sec + 0.06, yy, label = sprintf("%s: %.2f s", pct(threshold), crossing_gap_sec)),
              hjust = 0, size = 2.9, colour = INK) +
    geom_point(data = tr, aes(crossing_gap_sec, y - 0.33), shape = 25, fill = "white", colour = INK2, size = 2) +
    geom_point(data = av, aes(crossing_gap_sec, y - 0.33), shape = 23, fill = INK2, colour = "white", size = 2) +
    scale_y_continuous(breaks = rows$y, labels = rows$label, limits = c(-0.6, 1.75)) +
    scale_x_continuous(limits = c(0, 5), expand = c(0, 0)) + coord_cartesian(clip = "off") +
    labs(x = "Gap to the car ahead when the undercut starts (s)", y = NULL,
         caption = "Bars: frozen 2018\u20132024 crossing with its 95% range.  \u25bd 2018\u20132023 fit at medians.  \u25c6 2018\u20132023 fit averaged over real pairs.") +
    theme_report() + theme(axis.text.y = element_text(colour = rows$colour, face = "bold", size = 9.5),
                           plot.margin = margin(5, 60, 5, 5),
                           panel.grid.major.y = element_blank(), panel.grid.major.x = element_line(colour = GRIDC),
                           legend.position = "top", plot.caption = element_text(colour = MUTED, size = 7.5, hjust = 0))
  save_fig(p, "window_zones.png", 7.6, 3.6)
}

# ---------------------------------------------------------------- 3-5. held-out seasons

held_out <- function() {
  tune <- rd(R_OUT, "tuning", "tune_metrics.csv")
  t <- tune[model_id %in% c("primary_combined_v1", "baseline_gap_v1")]
  t[, model_id := fifelse(model_id == "primary_combined_v1", "final_v1", model_id)]
  rbind(t[, .(season = "2024 selection", outcome = "success_h3", model_id, pairs = scored_pairs, races = scored_races,
              log_loss, mean_prediction, observed_rate)],
        rd(R_OUT, "locked", "heldout_scores.csv")[, .(season = fifelse(split == "test", "2025 locked test", "2026 transfer"),
              outcome, model_id, pairs = scored_pairs, races = scored_races, log_loss, mean_prediction, observed_rate)])
}

SEASON_ORDER <- c("2024 selection", "2025 locked test", "2026 transfer")

fig_scoreboard <- function() {
  h <- held_out()
  d <- dcast(h, season + outcome ~ model_id, value.var = "log_loss")[, diff := final_v1 - baseline_gap_v1]
  iv <- rd(R_OUT, "locked", "heldout_scores.csv")[model_id == "final_v1",
          .(season = fifelse(split == "test", "2025 locked test", "2026 transfer"), outcome, lo = ll_diff_lo, hi = ll_diff_hi)]
  d <- merge(d, iv, by = c("season", "outcome"), all.x = TRUE)
  d <- merge(d, h[model_id == "final_v1", .(season, outcome, pairs, races)], by = c("season", "outcome"))
  d[, y := (3 - match(season, SEASON_ORDER)) + ifelse(outcome == "success_h3", 0.12, -0.12)]
  d[, kind := fifelse(is.na(lo), "2024: chosen on this season, no interval",
                      fifelse(outcome == "success_h3", "Three laps after the stop", "Common lap"))]
  p <- ggplot(d, aes(diff, y)) + geom_vline(xintercept = 0, colour = INK) +
    geom_errorbarh(aes(xmin = lo, xmax = hi), height = 0, colour = FINAL, linewidth = 0.8, na.rm = TRUE) +
    geom_point(aes(shape = kind), colour = FINAL, fill = "white", size = 2.6, stroke = 1.1) +
    scale_shape_manual(values = c("Three laps after the stop" = 16, "Common lap" = 15, "2024: chosen on this season, no interval" = 21)) +
    geom_text(aes(x = 0.26, label = sprintf("%+.3f   %d pairs, %d races", diff, pairs, races)), hjust = 0, size = 2.8, colour = INK2) +
    annotate("text", x = -0.195, y = 2.55, label = "\u2190 final model better", hjust = 0, size = 2.8, colour = INK2) +
    annotate("text", x = 0.245, y = 2.55, label = "gap-only better \u2192", hjust = 1, size = 2.8, colour = INK2) +
    scale_y_continuous(breaks = 2:0, labels = SEASON_ORDER, limits = c(-0.6, 2.6)) +
    coord_cartesian(xlim = c(-0.2, 0.25), clip = "off") +
    labs(x = "Log loss, final model minus gap-only curve", y = NULL) + theme_report() +
    theme(panel.grid.major.y = element_blank(), panel.grid.major.x = element_line(colour = GRIDC),
          axis.text.y = element_text(colour = INK), legend.position = "top", plot.margin = margin(5, 150, 5, 5))
  save_fig(p, "heldout_scoreboard.png", 7.6, 3.6)
}

fig_predicted_vs_observed <- function() {
  h <- held_out()[outcome == "success_h3"]
  h[, y := 3 - match(season, SEASON_ORDER)]
  obs <- unique(h[, .(season, y, observed_rate, pairs)])
  # Put the "observed" label on the side with no connector lines, as in the Python figure.
  obs[, left := vapply(season, function(s) min(h[season == s, mean_prediction]) >= observed_rate[1], logical(1)), by = season]
  pr <- h[, .(season, y = y + ifelse(model_id == "final_v1", 0.2, -0.2), y0 = y, model_id, p = mean_prediction)]
  pr <- merge(pr, obs[, .(season, observed_rate)], by = "season")
  pr[, who := fifelse(model_id == "final_v1", "Final model, mean prediction", "Gap-only curve, mean prediction")]
  p <- ggplot() +
    geom_segment(data = pr, aes(x = 100 * observed_rate, xend = 100 * p, y = y0, yend = y, colour = who), alpha = 0.6) +
    geom_point(data = pr, aes(100 * p, y, colour = who), size = 3) +
    geom_text(data = pr, aes(100 * p + ifelse(p >= observed_rate, 0.3, -0.3), y, label = sprintf("%.1f%%", 100 * p),
                             hjust = ifelse(p >= observed_rate, 0, 1)), size = 2.7, colour = INK2) +
    geom_point(data = obs, aes(100 * observed_rate, y, shape = "Observed"), colour = INK, size = 2.8) +
    geom_text(data = obs, aes(100 * observed_rate + ifelse(left, -0.35, 0.35), y, hjust = ifelse(left, 1, 0),
                              label = sprintf("observed %.1f%%", 100 * observed_rate)), size = 2.8, colour = INK) +
    geom_text(data = obs, aes(27.6, y, label = sprintf("%d pairs", pairs)), hjust = 0, size = 2.8, colour = MUTED) +
    scale_colour_manual(values = c("Final model, mean prediction" = FINAL, "Gap-only curve, mean prediction" = BASE)) +
    scale_shape_manual(values = c(Observed = 18)) +
    scale_y_continuous(breaks = 2:0, labels = SEASON_ORDER, limits = c(-0.6, 2.6)) + xlim(12.5, 29.5) +
    labs(x = "Share of undercuts that kept the place, three laps after the stop (%)", y = NULL) + theme_report() +
    theme(panel.grid.major.y = element_blank(), panel.grid.major.x = element_line(colour = GRIDC), legend.position = "top")
  save_fig(p, "predicted_vs_observed.png", 7.2, 3.3)
}

wilson <- function(s, n, z = 1.96) {
  p <- s / n; centre <- (p + z^2 / (2 * n)) / (1 + z^2 / n)
  half <- z * sqrt(p * (1 - p) / n + z^2 / (4 * n^2)) / (1 + z^2 / n)
  list(lo = centre - half, hi = centre + half)
}

fig_calibration <- function() {
  c <- rbindlist(lapply(c("test", "transfer"), function(s)
    fread(file.path(LOCKED_DIR, s, "calibration.csv"))[, season := fifelse(s == "test", "2025 locked test", "2026 transfer")]))
  c <- c[outcome == "success_h3"]
  c[, successes := round(n * observed_rate)]
  w <- wilson(c$successes, c$n); c[, `:=`(lo = w$lo, hi = w$hi)]
  c[, who := fifelse(model_id == "final_v1", "Final model", "Gap-only curve")]
  p <- ggplot(c, aes(mean_prediction, observed_rate, colour = who)) +
    geom_abline(slope = 1, intercept = 0, colour = MUTED, linetype = "dotted") +
    geom_linerange(aes(ymin = lo, ymax = hi), alpha = 0.45, linewidth = 0.8) +
    geom_point(aes(size = n, fill = who), shape = 21, colour = "white", stroke = 0.6, alpha = 0.9) +
    # Each count sits just beyond its marker's edge, so it clears markers of any size.
    geom_text(aes(x = mean_prediction + 0.03 + 0.007 * sqrt(n), y = observed_rate + 0.025 + 0.005 * sqrt(n), label = n),
              size = 2.5, hjust = 0, show.legend = FALSE) +
    facet_wrap(~season) + scale_colour_manual(values = c("Final model" = FINAL, "Gap-only curve" = BASE), aesthetics = c("colour", "fill")) +
    scale_size_area(max_size = 7, guide = "none") + coord_equal(xlim = c(0, 1), ylim = c(0, 1)) +
    labs(x = "Mean predicted probability", y = "Observed share",
         caption = "Three-lap outcome; saved bin counts. Pair-level Wilson bars ignore shared races;\nthese are descriptive, not race-aware calibration tests.") +
    theme_report() + theme(panel.grid.major.x = element_line(colour = GRIDC), plot.caption = element_text(colour = MUTED, hjust = 0.5, size = 7.5),
                           strip.text = element_text(hjust = 0, colour = INK))
  save_fig(p, "calibration_2025_2026.png", 7.4, 3.9)
}

# ---------------------------------------------------------------- 6-7. sensitivity

GROUP_NAMES <- c(d1 = "Rival waits 1 lap", d23 = "Rival waits 2\u20133 laps")

fig_averaged_window <- function() {
  w <- rd(R_OUT, "sensitivity", "averaged_window.csv")[outcome == "success_common_h3"]
  w[, panel := factor(GROUP_NAMES[delay_group], levels = GROUP_NAMES)]
  long <- rbind(w[, .(panel, delay_group, gap_sec, p = p_averaged, curve = "Averaged over real training pairs")],
                w[, .(panel, delay_group, gap_sec, p = p_medians, curve = "Training medians (no car between)")])
  p <- ggplot() + geom_hline(yintercept = c(0.25, 0.5), colour = MUTED, linetype = "dotted", linewidth = 0.4) +
    geom_ribbon(data = w, aes(gap_sec, ymin = p_averaged_lo, ymax = p_averaged_hi, fill = delay_group), alpha = 0.15) +
    geom_line(data = long, aes(gap_sec, p, colour = delay_group, linetype = curve), linewidth = 0.8) +
    facet_wrap(~panel) + scale_colour_manual(values = c(d1 = D1, d23 = D23), guide = "none") +
    scale_fill_manual(values = c(d1 = D1, d23 = D23), guide = "none") +
    scale_linetype_manual(values = c("Averaged over real training pairs" = "solid", "Training medians (no car between)" = "dashed")) +
    scale_x_continuous(limits = c(0, 6)) + scale_y_continuous(limits = c(0, 1)) +
    labs(x = "Starting gap (s)", y = "Chance of keeping the place, common lap") + theme_report() +
    theme(strip.text = element_text(hjust = 0, colour = INK))
  save_fig(p, "averaged_window.png", 9, 3.8)
}

fig_horizon_window <- function() {
  h <- rd(R_OUT, "sensitivity", "horizon_window.csv")
  h[, panel := factor(GROUP_NAMES[delay_group], levels = GROUP_NAMES)]
  labs3 <- c(success_h0 = "0 laps (later out-lap)", success_h3 = "3 laps (primary)", success_h5 = "5 laps")
  h[, horizon := factor(labs3[outcome], levels = labs3)]
  p <- ggplot(h, aes(gap_sec, p_medians, colour = delay_group, linetype = horizon)) +
    geom_hline(yintercept = c(0.25, 0.5), colour = MUTED, linetype = "dotted", linewidth = 0.4) +
    geom_line(linewidth = 0.8) + facet_wrap(~panel) +
    scale_colour_manual(values = c(d1 = D1, d23 = D23), guide = "none") +
    scale_linetype_manual(values = c("dotted", "solid", "dashed"), name = "Ahead through") +
    scale_x_continuous(limits = c(0, 6)) + scale_y_continuous(limits = c(0, 1)) +
    labs(x = "Starting gap (s)", y = "Chance of keeping the place") + theme_report() +
    theme(strip.text = element_text(hjust = 0, colour = INK), legend.title = element_text(size = 8))
  save_fig(p, "horizon_window.png", 9, 3.8)
}

# ---------------------------------------------------------------- 8-9. simulation

fig_monte_carlo <- function(mc, grid) {
  suppressPackageStartupMessages(library(patchwork))
  panels <- lapply(names(mc), function(g) {
    r <- mc[[g]]; n <- length(r$y)
    held <- sort(r$y, decreasing = TRUE)
    dots <- data.table(x = rep(0:24, length.out = n), y = rep(19:0, each = 25)[seq_len(n)],
                       what = ifelse(held, "Undercut held, three laps after the common lap", "Rival kept the place"))
    ref <- grid[delay_group == "d1" & gap_sec == as.numeric(g) & extra_pit_sec == 0, success_rate]
    d <- ggplot(dots, aes(x, y, colour = what)) + geom_point(size = 1.4) + coord_equal() +
      scale_colour_manual(values = c("Undercut held, three laps after the common lap" = HELD, "Rival kept the place" = LOST)) +
      labs(title = sprintf("%.0f s gap: held in %d of %d (%s)", as.numeric(g), sum(r$y), n, pct(mean(r$y))),
           subtitle = sprintf("4,000-cycle run in scenario_grid.csv: %s", pct(ref))) +
      theme_void(base_size = 9) + theme(legend.position = "bottom", legend.title = element_blank(),
                                        plot.title = element_text(colour = INK, size = 10), plot.subtitle = element_text(colour = MUTED, size = 8))
    hst <- ggplot(data.table(p = 100 * r$p), aes(p)) + geom_histogram(breaks = seq(0, 100, 5), fill = BAR, colour = "white") +
      geom_vline(xintercept = 100 * mean(r$p), colour = INK, linetype = "dashed") +
      annotate("text", x = 100 * mean(r$p), y = Inf, label = sprintf("mean %s", pct(mean(r$p))), vjust = 1.2, hjust = -0.1, size = 3) +
      scale_x_continuous(limits = c(0, 100), breaks = seq(0, 100, 25), labels = function(x) paste0(x, "%")) +
      labs(x = if (g == tail(names(mc), 1)) "Chance the undercut holds" else NULL, y = NULL,
           title = if (g == names(mc)[1]) sprintf("Predicted chance across the %d cycles", n) else NULL) +
      theme_report(9) + theme(axis.text.y = element_blank(), panel.grid.major.y = element_blank())
    d | hst
  })
  p <- wrap_plots(panels, ncol = 1) + plot_layout(guides = "collect") & theme(legend.position = "bottom")
  save_fig(p, "report_monte_carlo_500.png", 8.2, 5.8)
}

fig_replay <- function(lead, rec, p_before) {
  codes <- c(max_verstappen = "VER", hamilton = "HAM")
  cc <- codes[[rec$chaser]]; ll <- codes[[rec$leader]]
  lo <- rec$ref_lap - 4; hi <- rec$common_lap + 4
  g <- lead[lap >= lo & lap <= hi]
  check <- rec$common_lap:(rec$common_lap + 3)
  g[, inside := lap %in% check]
  verdict <- if (all(g[inside == TRUE]$lead_sec > 0)) "yes, the undercut held" else "no"
  first <- g[lap == rec$ref_lap]$lead_sec; after <- g[lap == rec$comparison_lap]$lead_sec
  p <- ggplot(g, aes(lap, lead_sec)) +
    annotate("rect", xmin = min(check) - 0.4, xmax = max(check) + 0.4, ymin = -Inf, ymax = Inf, fill = "#dbe8f7") +
    geom_hline(yintercept = 0, colour = INK, linewidth = 0.4) + geom_line(colour = MUTED) +
    geom_point(aes(colour = inside, size = inside)) + scale_colour_manual(values = c(`FALSE` = INK2, `TRUE` = HELD), guide = "none") +
    scale_size_manual(values = c(`FALSE` = 1.6, `TRUE` = 2.3), guide = "none") +
    geom_vline(xintercept = c(rec$chaser_stop_lap, rec$leader_stop_lap) + 0.5, colour = MUTED, linetype = "dotted") +
    annotate("text", x = rec$chaser_stop_lap + 0.4, y = -21.5, label = sprintf("%s stops\n(in-lap %d)", cc, rec$chaser_stop_lap),
             hjust = 1, vjust = 0, size = 2.9, colour = INK2) +
    annotate("text", x = rec$leader_stop_lap + 0.6, y = -21.5, label = sprintf("%s stops\n(in-lap %d)", ll, rec$leader_stop_lap),
             hjust = 0, vjust = 0, size = 2.9, colour = INK2) +
    annotate("text", x = min(check) - 0.3, y = -6, label = sprintf("Check from the common lap\n(%d) to lap %d:\nahead at every lap end?\n%s",
             min(check), max(check), verdict), hjust = 0, vjust = 1, size = 2.9, colour = INK2) +
    annotate("text", x = rec$ref_lap - 0.2, y = first + 1.5, label = sprintf("%s %.1f s behind %s\nbefore the stops", cc, abs(first), ll),
             hjust = 1, vjust = 0, size = 2.9, colour = INK) +
    annotate("text", x = rec$comparison_lap + 0.2, y = after + 1.5, label = sprintf("%s %.1f s ahead\nafter both stops", cc, after),
             hjust = 0, vjust = 0, size = 2.9, colour = INK) +
    scale_x_continuous(breaks = lo:hi, limits = c(lo - 0.5, hi + 0.5)) + coord_cartesian(ylim = c(-22, 13)) +
    labs(x = "Lap", y = sprintf("%s's lead over %s (s)", cc, ll),
         title = sprintf("%d United States Grand Prix: %s stops first, %s waits %d laps. Model chance before the stop: %s",
                         rec$year, cc, ll, rec$delay, pct(p_before))) + theme_report(9)
  save_fig(p, "report_replay_cycle.png", 8.2, 3.9)
}

run_figures <- function(raw = NULL) {
  fig_undercut_window(); fig_window_zones(); fig_scoreboard(); fig_predicted_vs_observed(); fig_calibration()
  fig_averaged_window(); fig_horizon_window()
  train <- sim_training(read_pairs()); m <- sim_model(train)
  fig_monte_carlo(monte_carlo_500(m, train), rd(R_OUT, "simulation", "scenario_grid.csv"))
  if (!is.null(raw)) {
    rec <- train[battle_id == REPORT_REPLAY]
    fig_replay(recorded_lead(raw, rec), rec, predict_model(m, rec))
  }
  msg("figures written to %s", FIG_OUT)
}

# ======================================================================================
# Step 12: the Pit Wall data (2025 battles, lap by lap)
# (until #85 this was R/pitwall/build_data.R)
# ======================================================================================

# The Pit Wall's data: four CSV files in R/pitwall/data/ that the dashboard's Pit Wall tab
# reads (R/dashboard/app.R):
#   battles.csv       one row per 2025 core pit battle (130): who, laps, frozen chance
#   laps.csv          one row per battle and lap: gap, positions, tyres; on decision laps
#                     also the model's inputs and chances
#   meta.csv          one row: model, outcome, fitting pairs and races, share of one-lap responses
#   results_2025.csv  each battle's recorded result, read one battle at a time for the
#                     Reveal only (DECISIONS D-020); nothing here summarises it

PITWALL_DATA_DIR <- file.path(ROOT, "R", "pitwall", "data")
PITWALL_FEATURES <- c("tyre_age_diff", "circuit_pitlane_median_sec", "rejoin_traffic_cars", "cars_between_at_ref",
                      "overtaking_difficulty", "recent_pace_diff_sec", "track_temp_c")
PITWALL_LAP_COLS <- c("battle_id", "lap", "gap", "pos_c", "pos_l", "tyre_c", "tyre_l", "cmp_c", "cmp_l", "status",
                      "decision", "note", "p_d1", "p_d23", "p", PITWALL_FEATURES)

# ---------------------------------------------------------------- the Pit Wall's CSV files

#' Flat tables from build_data.R's list of battles (each with its laps and, for the
#' reveal, its result).
pitwall_tables <- function(battles, meta) {
  num <- function(x) if (is.null(x) || (length(x) == 1 && is.na(x))) NA_real_ else as.numeric(x)
  chr <- function(x) if (is.null(x) || (length(x) == 1 && is.na(x))) NA_character_ else as.character(x)
  b <- rbindlist(lapply(battles, function(x) data.table(
    battle_id = x$id, event_id = x$event_id, round = as.integer(x$round), race = x$race, circuit = x$circuit,
    chaser_id = x$chaser$id, chaser_code = x$chaser$code, chaser_team = x$chaser$team,
    leader_id = x$leader$id, leader_code = x$leader$code, leader_team = x$leader$team,
    ref_lap = as.integer(x$ref_lap), chaser_stop_lap = as.integer(x$chaser_stop_lap),
    leader_stop_lap = as.integer(x$leader_stop_lap), delay = as.integer(x$delay),
    comparison_lap = as.integer(x$comparison_lap), frozen_p = num(x$frozen_p))))
  l <- rbindlist(lapply(battles, function(x) rbindlist(lapply(x$laps, function(k) {
    row <- data.table(battle_id = x$id, lap = as.integer(k$lap), gap = num(k$gap),
                      pos_c = num(k$pos_c), pos_l = num(k$pos_l), tyre_c = num(k$tyre_c), tyre_l = num(k$tyre_l),
                      cmp_c = chr(k$cmp_c), cmp_l = chr(k$cmp_l), status = chr(k$status),
                      decision = !is.null(k$feat), note = chr(k$note),
                      p_d1 = num(k$p_d1), p_d23 = num(k$p_d23), p = num(k$p))
    for (f in PITWALL_FEATURES) set(row, j = f, value = num(k$feat[[f]]))
    row
  }))))
  for (col in c("pos_c", "pos_l", "tyre_c", "tyre_l")) set(l, j = col, value = as.integer(l[[col]]))
  r <- rbindlist(lapply(battles, function(x) data.table(
    battle_id = x$id, success = as.integer(num(x$result$success)), status = chr(x$result$status),
    gap_at_comparison = num(x$result$gap_at_comparison))))
  list(battles = b, laps = l[, ..PITWALL_LAP_COLS], results = r, meta = as.data.table(meta))
}

write_pitwall_tables <- function(t, dir = PITWALL_DATA_DIR) {
  dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  w <- function(x, f) fwrite(x, file.path(dir, f), na = "NA")
  w(t$battles, "battles.csv"); w(t$laps, "laps.csv"); w(t$meta, "meta.csv"); w(t$results, "results_2025.csv")
  invisible(dir)
}

# build_data.R: the lap-by-lap data behind the Pit Wall Assistant (issue #68).
#
# The demo replays real 2025 pit battles. For every lap before the chaser's stop it
# asks the frozen model: "if the chaser boxed at the end of this lap, how likely is
# the undercut to stick?" The answer uses only what is known at the end of that lap,
# exactly as the pairs table does at the real reference lap (step 2).
#
#   Rscript R/analysis.R <path to F1_Pit_Wall_2018_2026>   (step 12)
#
# Writes the CSV files in R/pitwall/data/ (read by R/dashboard/app.R): battles, laps, meta and
# the per-battle results for the Reveal. The raw snapshot is never committed; only these
# small derived files are (gaps, positions, tyres and model chances for 130 battles).
#
# Held-out seasons (CLAUDE.md, DECISIONS D-020):
#   * The model is the frozen final_v1: the 2018 to 2024 refit that step 9
#     repeats. Nothing is fitted on 2025 or 2026.
#   * At each battle's real reference lap the chance must equal the frozen prediction
#     in R/output/frozen/predictions.csv; the script stops if it does not.
#   * The 2025 locked test already ran once (27 Nov 2026). The demo shows each
#     battle's own recorded result after a reveal, and this script computes no
#     rate, score or summary of 2025 outcomes.


PITWALL_DIR <- file.path(ROOT, "R", "pitwall")
DEMO_YEAR <- 2025
MODEL_ID <- "final_v1"
OUTCOME <- "success_h3"     # primary outcome: ahead at every lap boundary comparison_lap..+3
LOOKBACK <- 12              # decision laps shown before the real stop
FOLLOW <- 3                 # laps shown after the comparison lap (the 3-lap horizon)

# ---------------------------------------------------------------- frozen model

#' Refit final_v1 on the 2018-2024 core pairs: the frozen model (D-012), as in
#' step 9. read_pairs(keep_tune = TRUE) blanks every 2025/2026 outcome.
frozen_model <- function() {
  pairs <- read_pairs(keep_tune = TRUE)
  fit_rows <- pairs[in_core == 1 & split %in% c("train", "tune")]
  m <- fit_model(SPECS[[MODEL_ID]], fit_rows, OUTCOME)
  stopifnot(m$converged)
  # How rivals usually respond, from the training races' pair counts (no outcome read):
  # the share of one-lap responses among 2018-2023 core pairs.
  train <- pairs[in_core == 1 & split == "train"]
  list(model = m, share_d1 = mean(train$delay_group == "d1"), fit_pairs = m$n, fit_races = m$races)
}

#' Chance for one lap's features under each rival response, and the blend.
chances <- function(m, share_d1, feats) {
  d1 <- predict_model(m, cbind(feats, delay_group = "d1"))
  d23 <- predict_model(m, cbind(feats, delay_group = "d23"))
  list(d1 = d1, d23 = d23, blend = share_d1 * d1 + (1 - share_d1) * d23)
}

# ---------------------------------------------------------------- recorded results

#' Each 2025 battle's recorded result, for the reveal only.
#'
#' read_pairs() blanks these columns on purpose, so they are read here directly and
#' only for the rows the demo shows. Nothing is aggregated: each value goes into
#' results_2025.csv next to its own battle id (D-020).
recorded_results <- function(ids) {
  p <- fread(file.path(R_DERIVED, "pairs.csv"), na.strings = "NA",
             colClasses = list(character = c("battle_id", "event_id")),
             select = c("battle_id", "signed_gap_comparison_sec", "horizon3_status", OUTCOME))
  p[match(ids, battle_id)]
}

# ---------------------------------------------------------------- one battle

#' Laps of one battle: decision laps (with model chances) and the replay laps after.
battle_timeline <- function(p, ev, ev_laps, ev_stops, fm, temp_pace) {
  c <- p$chaser; l <- p$leader
  n_lap <- nrow(ev$time)
  # Start after both cars' previous stops (a lap before that is a different stint).
  prev_out <- ev_stops[driver_ref %in% c(c, l) & stop_lap < p$chaser_stop_lap, outlap_number]
  first <- max(c(2L, p$ref_lap - LOOKBACK + 1L, if (length(prev_out)) max(prev_out) + 1L))
  last <- min(n_lap, p$comparison_lap + FOLLOW)
  row_of <- function(drv, k, col) {
    v <- ev_laps[DriverId == drv & LapNumber == k][[col]]
    if (length(v)) v[1] else NA
  }
  laps <- lapply(first:last, function(k) {
    tc <- at(ev$time, c, k, NA_real_); tl <- at(ev$time, l, k, NA_real_)
    lap <- list(
      lap = k,
      gap = if (is.finite(tc) && is.finite(tl)) np_round(tc - tl, 3) else NA,   # + means chaser behind
      pos_c = row_of(c, k, "Position"), pos_l = row_of(l, k, "Position"),
      tyre_c = row_of(c, k, "TyreLife"), tyre_l = row_of(l, k, "TyreLife"),
      cmp_c = row_of(c, k, "Compound"), cmp_l = row_of(l, k, "Compound"),
      status = row_of(c, k, "TrackStatus"))
    if (k <= p$ref_lap) {
      # The features the pairs table would hold if k were the reference lap.
      f <- data.table(
        gap_before_sec = lap$gap,
        tyre_age_diff = at(ev$tyre, c, k, NA_real_) - at(ev$tyre, l, k, NA_real_),
        circuit_pitlane_median_sec = p$circuit_pitlane_median_sec,
        rejoin_traffic_cars = projected_traffic(ev$crossings, tc, c, l, p$circuit_pitlane_median_sec),
        cars_between_at_ref = cars_between(ev$time, c, l, k),
        overtaking_difficulty = p$overtaking_difficulty,
        recent_pace_diff_sec = temp_pace[ref_lap == k]$recent_pace_diff_sec,
        track_temp_c = temp_pace[ref_lap == k]$track_temp_c)
      in_range <- is.finite(lap$gap) && lap$gap > 0 && lap$gap <= CORE_MAX_GAP_SEC
      lap$note <- if (!is.finite(lap$gap)) "no timing" else if (lap$gap <= 0) "chaser ahead"
                  else if (lap$gap > CORE_MAX_GAP_SEC) "gap over 6 s" else if (!(lap$status %in% "1")) "not green" else ""
      if (in_range) {
        ch <- chances(fm$model, fm$share_d1, f)
        lap$p_d1 <- np_round(ch$d1, 6); lap$p_d23 <- np_round(ch$d23, 6); lap$p <- np_round(ch$blend, 6)
      }
      lap$feat <- lapply(as.list(f[, !"gap_before_sec"]), function(v) if (is.na(v)) NA else np_round(v, 3))
    }
    lap
  })
  laps
}

# ---------------------------------------------------------------- build

build_pitwall_data <- function(raw) {
  fm <- frozen_model()
  msg("frozen %s refit: %d pairs, %d races; share of one-lap responses in training = %.3f",
      MODEL_ID, fm$fit_pairs, fm$fit_races, fm$share_d1)

  pairs <- read_pairs()        # every 2025 outcome blanked here
  battles <- pairs[in_core == 1 & year == DEMO_YEAR]
  setorder(battles, round, ref_lap)
  frozen <- fread(file.path(R_OUT, "frozen", "predictions.csv"))[
    model_id == MODEL_ID & outcome == OUTCOME]

  cols <- unique(c(FEATURE_COLS, LAP_COLS, "Driver", "Position", "Compound"))
  raw_data <- load_raw(raw, lap_cols = cols)
  laps <- raw_data$laps[year == DEMO_YEAR]
  stops <- raw_data$stops[year == DEMO_YEAR]
  catalog <- raw_data$catalog[year == DEMO_YEAR]
  Encoding(catalog$race_name) <- "UTF-8"   # e.g. "São Paulo": the raw file is UTF-8 whatever the locale

  out <- list(); worst <- 0
  for (event in unique(battles$event_id)) {
    ev_laps <- laps[event_id == event]; ev_stops <- stops[event_id == event]
    ev <- make_event_features(ev_laps, ev_stops)
    code <- unique(ev_laps[, .(DriverId, Driver, Team)])
    code <- code[!duplicated(DriverId)]
    for (i in which(battles$event_id == event)) {
      p <- battles[i]
      # Recent pace and track temperature for every candidate reference lap at once.
      ks <- seq(max(2L, p$ref_lap - LOOKBACK - 2L), p$ref_lap)
      temp_pace <- add_candidates(data.table(battle_id = paste(p$battle_id, ks), event_id = event,
                                             chaser = p$chaser, leader = p$leader, ref_lap = ks), laps)
      temp_pace[, ref_lap := ks]
      tl <- battle_timeline(p, ev, ev_laps, ev_stops, fm, temp_pace)
      # Check: at the real reference lap, with the real rival response, the chance is
      # the frozen prediction.
      ref <- tl[[which(vapply(tl, `[[`, 0L, "lap") == p$ref_lap)]]
      mine <- if (p$delay_group == "d1") ref$p_d1 else ref$p_d23
      want <- frozen[battle_id == p$battle_id]$p_success
      worst <- max(worst, abs(mine - want))
      if (abs(mine - want) > 2e-6) stop(sprintf("%s: %.6f here vs %.6f frozen", p$battle_id, mine, want))
      out[[length(out) + 1]] <- list(
        id = p$battle_id, event_id = event, round = p$round,
        race = catalog[event_id == event]$race_name, circuit = p$circuitRef,
        chaser = list(id = p$chaser, code = code[DriverId == p$chaser]$Driver, team = code[DriverId == p$chaser]$Team),
        leader = list(id = p$leader, code = code[DriverId == p$leader]$Driver, team = code[DriverId == p$leader]$Team),
        ref_lap = p$ref_lap, chaser_stop_lap = p$chaser_stop_lap, leader_stop_lap = p$leader_stop_lap,
        delay = p$delay, comparison_lap = p$comparison_lap, frozen_p = want,
        laps = tl)
    }
  }
  # The reveal: each battle's own recorded result (no aggregation, D-020).
  res <- recorded_results(vapply(out, `[[`, "", "id"))
  for (j in seq_along(out)) {
    out[[j]]$result <- list(success = res[[OUTCOME]][j], status = res$horizon3_status[j],
                            gap_at_comparison = res$signed_gap_comparison_sec[j])
  }
  meta <- list(model = MODEL_ID, outcome = OUTCOME, fitted_on = "2018-2024 core pairs (frozen, D-012)",
               fit_pairs = fm$fit_pairs, fit_races = fm$fit_races, share_d1 = np_round(fm$share_d1, 4),
               core_max_gap = CORE_MAX_GAP_SEC, built = format(Sys.Date()))
  write_pitwall_tables(pitwall_tables(out, meta))
  msg("wrote %d battles from %d races to %s; largest difference from the frozen predictions %.1e",
      length(out), length(unique(battles$event_id)), PITWALL_DATA_DIR, worst)
  invisible(out)
}

# ======================================================================================
# The run, in order (until #85 this was R/run_all.R)
# ======================================================================================
#
#     Rscript R/analysis.R <path to F1_Pit_Wall_2018_2026>

if (sys.nframe() == 0) {
  args <- commandArgs(trailingOnly = TRUE)
  if (length(args) != 1) stop("usage: Rscript R/analysis.R <path to F1_Pit_Wall_2018_2026>")
  raw <- normalizePath(args[1], mustWork = TRUE)
  started <- Sys.time()
  step <- function(label, expr) {
    t0 <- Sys.time(); msg("\n== %s", label)
    force(expr)
    msg("   (%.1f min)", as.numeric(difftime(Sys.time(), t0, units = "mins")))
  }

  step("1. Pairs and no-response records from the raw laps", run_pairs(raw))
  step("2. Decision-time features and the 2024 candidate terms", run_features(raw))
  pairs <- read_pairs()                                  # 2024-2026 outcomes blanked from here on
  step("3. Model fits, the training window and the lme4 cross-check", {
    run_training_fits(pairs); for (oc in GRID_OUTCOMES) run_training_window(pairs, oc); run_lme4_check(pairs)
  })
  step("4. Whole-race bootstrap of the window (1,000 draws per outcome)", {
    for (oc in c("success_common_h3", "success_h3")) bootstrap_window(pairs, oc)
    write_app_window()                                   # the grid the Shiny app in demo/ reads
  })
  step("5. Training-season sensitivity checks", run_sensitivity(pairs))
  step("6. Observed rates by gap and extensions 1 to 4", run_extensions(pairs))
  step("6b. Extension 8: car and driver strength (needs the raw laps)", run_car_driver(raw, pairs))
  step("7. Checks that need the raw laps", run_raw_checks(raw, pairs))
  step("8. Monte Carlo simulation", run_simulation(pairs))
  step("9. The 2024 selection and the 2018-2024 freeze refit (reads 2024 outcomes)", {
    tune_pairs <- read_pairs(keep_tune = TRUE)
    run_tuning(tune_pairs); run_freeze(tune_pairs)
    if (!HAVE_PYTHON) write_extreme_predictions(pairs)
  })
  step("10. The locked 2025 and 2026 results, read from the saved files", run_locked())
  step("11. Figures", run_figures(raw))
  step("12. The Pit Wall data: 2025 battles lap by lap with the frozen model", build_pitwall_data(raw))
  step("13. Every R table against the committed Python one", {
    if (HAVE_PYTHON) { source(file.path(ROOT, "R", "tests.R")); run_verify() }
    else msg("skipped: the Python reference copies are only in the repository")
  })
  msg("\nAll steps done in %.0f minutes. Results are in R/output/ and R/pitwall/data/.",
      as.numeric(difftime(Sys.time(), started, units = "mins")))
}
