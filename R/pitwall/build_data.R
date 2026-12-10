# build_data.R: the lap-by-lap data behind the Pit Wall Assistant (issue #68).
#
# The demo replays real 2025 pit battles. For every lap before the chaser's stop it
# asks the frozen model: "if the chaser boxed at the end of this lap, how likely is
# the undercut to stick?" The answer uses only what is known at the end of that lap,
# exactly as the pairs table does at the real reference lap (R/02_features.R).
#
#   Rscript R/pitwall/build_data.R <path to F1_Pit_Wall_2018_2026>
#
# Writes R/pitwall/data/pitwall_2025.json. The raw snapshot is never committed; only
# this small derived file is (gaps, positions, tyres and model chances for 130 battles).
#
# Held-out seasons (CLAUDE.md, DECISIONS D-020):
#   * The model is the frozen final_v1: the 2018 to 2024 refit that R/09_tune_freeze.R
#     repeats. Nothing is fitted on 2025 or 2026.
#   * At each battle's real reference lap the chance must equal the frozen prediction
#     in R/output/frozen/predictions.csv; the script stops if it does not.
#   * The 2025 locked test already ran once (27 Nov 2026). The demo shows each
#     battle's own recorded result after a reveal, and this script computes no
#     rate, score or summary of 2025 outcomes.

if (!exists("ROOT")) source(Find(file.exists, file.path(c(".", "..", "../.."), "R", "setup.R")))
source(file.path(ROOT, "R", "01_pairs.R"))     # load_raw(), at()
source(file.path(ROOT, "R", "02_features.R"))  # make_event_features(), cars_between(), projected_traffic(), add_candidates()
source(file.path(ROOT, "R", "03_model.R"))     # SPECS, fit_model(), predict_model()
suppressPackageStartupMessages(library(jsonlite))

PITWALL_DIR <- file.path(ROOT, "R", "pitwall")
DATA_OUT <- file.path(PITWALL_DIR, "data", "pitwall_2025.json")
DEMO_YEAR <- 2025
MODEL_ID <- "final_v1"
OUTCOME <- "success_h3"     # primary outcome: ahead at every lap boundary comparison_lap..+3
LOOKBACK <- 12              # decision laps shown before the real stop
FOLLOW <- 3                 # laps shown after the comparison lap (the 3-lap horizon)

# ---------------------------------------------------------------- frozen model

#' Refit final_v1 on the 2018-2024 core pairs: the frozen model (D-012), as in
#' R/09_tune_freeze.R. read_pairs(keep_tune = TRUE) blanks every 2025/2026 outcome.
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
#' the JSON next to its own battle (D-020).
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
  dir.create(dirname(DATA_OUT), recursive = TRUE, showWarnings = FALSE)
  write_json(list(meta = meta, battles = out), DATA_OUT, auto_unbox = TRUE, na = "null", digits = NA)
  msg("wrote %d battles from %d races to %s; largest difference from the frozen predictions %.1e",
      length(out), length(unique(battles$event_id)), DATA_OUT, worst)
  invisible(out)
}

if (sys.nframe() == 0) {
  args <- commandArgs(trailingOnly = TRUE)
  if (length(args) != 1) stop("usage: Rscript R/pitwall/build_data.R <path to F1_Pit_Wall_2018_2026>")
  build_pitwall_data(args[1])
}
