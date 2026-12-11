# pitwall_data.R: the Pit Wall's data files, read and written in plain R (issue #82).
#
# build_data.R writes four CSV files in R/pitwall/data/; the dashboard's Pit Wall tab
# (R/dashboard/pitwall_tab.R) reads them. Until #82 the same data went to one JSON file
# that a standalone HTML page read with JavaScript; the CSV files hold the same values.
#
#   battles.csv       one row per 2025 core pit battle (130): who, laps, frozen chance
#   laps.csv          one row per battle and lap: gap, positions, tyres; on decision laps
#                     also the model's inputs and chances
#   meta.csv          one row: model, outcome, fitting pairs and races, share of one-lap responses
#   results_2025.csv  each battle's recorded result, read one battle at a time for the
#                     Reveal only (DECISIONS D-020); nothing here summarises it
#
# Also here: the support table behind the "read this chance as rough" note (issue #76),
# computed from the committed pairs file when the app starts.

PITWALL_DATA_DIR <- file.path(ROOT, "R", "pitwall", "data")
PITWALL_FEATURES <- c("tyre_age_diff", "circuit_pitlane_median_sec", "rejoin_traffic_cars", "cars_between_at_ref",
                      "overtaking_difficulty", "recent_pace_diff_sec", "track_temp_c")
PITWALL_LAP_COLS <- c("battle_id", "lap", "gap", "pos_c", "pos_l", "tyre_c", "tyre_l", "cmp_c", "cmp_l", "status",
                      "decision", "note", "p_d1", "p_d23", "p", PITWALL_FEATURES)

# ---------------------------------------------------------------- write (build_data.R)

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

# ---------------------------------------------------------------- read (the dashboard)

#' Battles, laps and meta. The recorded results are not read here (see pitwall_result()).
read_pitwall <- function(dir = PITWALL_DATA_DIR) {
  rd <- function(f, ...) fread(file.path(dir, f), na.strings = "NA", encoding = "UTF-8", ...)
  b <- rd("battles.csv", colClasses = list(character = c("battle_id", "event_id")))
  l <- rd("laps.csv", colClasses = list(character = c("battle_id", "status", "note", "cmp_c", "cmp_l")))
  # The battle list is ordered by race and decision lap, never by result.
  setorder(b, round, ref_lap)
  list(battles = b, laps = l, meta = rd("meta.csv"))
}

#' One battle's recorded result, for the Reveal. Reads only that battle's row (D-020).
pitwall_result <- function(id, dir = PITWALL_DATA_DIR) {
  r <- fread(file.path(dir, "results_2025.csv"), na.strings = "NA",
             colClasses = list(character = c("battle_id", "status")))
  r[battle_id == id]
}

# ---------------------------------------------------------------- how far to trust a lap's chance

#' Where the frozen model has data: its 2018-2024 core fitting pairs (features only, no
#' outcome is read). For each gap on a 0.1 s grid, the most cars between seen within
#' 0.5 s of it; for the continuous inputs, the 1st and 99th percentiles (issue #76).
support_table <- function(pairs = read_pairs()) {
  fit_rows <- pairs[in_core == 1 & year <= 2024]
  gaps <- round(seq(0, 6, by = 0.1), 1)
  cols <- c("tyre_age_diff", "recent_pace_diff_sec", "track_temp_c", "overtaking_difficulty", "circuit_pitlane_median_sec")
  list(
    source = "2018-2024 core pairs (the frozen model's fitting rows), features only",
    pairs = nrow(fit_rows),
    gap_grid = gaps,
    max_cars_near_gap = vapply(gaps, function(g) {
      v <- fit_rows[abs(gap_before_sec - g) <= 0.5, cars_between_at_ref]
      if (length(v)) as.integer(max(v)) else 0L
    }, 0L),
    range = lapply(setNames(cols, cols), function(col) {
      v <- as.numeric(fit_rows[[col]]); v <- v[!is.na(v)]
      unname(quantile(v, c(0.01, 0.99)))
    }))
}

TRUST_LABEL <- c(tyre_age_diff = "tyre-age difference", recent_pace_diff_sec = "recent pace", track_temp_c = "track temperature",
                 overtaking_difficulty = "circuit passing rate", circuit_pitlane_median_sec = "pit-lane time")

#' The note on a lap's chance: NULL, "rough" (3+ cars between, or an input outside the
#' 1st-99th percentile of the fitting pairs) or "none" (more cars between than any fitting
#' pair near this gap). One lap row of laps.csv.
trust_note <- function(row, support) {
  if (is.null(row) || !nrow(row) || is.na(row$p)) return(NULL)
  cars <- row$cars_between_at_ref
  i <- max(0, min(length(support$gap_grid) - 1, floor(row$gap * 10 + 0.5))) + 1   # rounds halves up, as the page did
  most <- support$max_cars_near_gap[i]
  if (!is.na(cars) && cars > most)
    return(list(level = "none", short = "No data behind this", text = sprintf(
      "No 2018 to 2024 pit cycle this close had this many cars running between the two (%d; the most seen was %d), so this chance has no data behind it.", cars, most)))
  out <- names(TRUST_LABEL)[vapply(names(TRUST_LABEL), function(k) {
    v <- row[[k]]; !is.na(v) && (v < support$range[[k]][1] || v > support$range[[k]][2]) }, TRUE)]
  bits <- character()
  if (!is.na(cars) && cars >= 3)
    bits <- c(bits, sprintf("%d cars are running between the two, a bunched-up field the model reads poorly", cars))
  if (length(out))
    bits <- c(bits, sprintf("the %s %s outside 98%% of past pit cycles", paste(TRUST_LABEL[out], collapse = " and "),
                            if (length(out) > 1) "are" else "is"))
  if (!length(bits)) return(NULL)
  list(level = "rough", short = "Rough estimate", text = paste0("Read this chance as rough: ", paste(bits, collapse = "; "), "."))
}

#' The race engineer's call for a chance.
pitwall_call <- function(p) {
  if (is.na(p)) return(list(word = "NO CALL", key = "faint"))
  if (p >= 0.5) return(list(word = "BOX NOW", key = "good"))
  if (p >= 0.25) return(list(word = "MARGINAL", key = "warning"))
  list(word = "STAY OUT", key = "critical")
}
