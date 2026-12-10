# Explorer calculations. Only local training data are accepted.
source("model_core.R", local=TRUE)
read_pairs <- function() {
 p <- fread(file.path("data", "pairs_train.csv"))
 if (anyNA(p$year) || anyNA(p$split) || any(!p$year %in% 2018:2023) || any(p$split != "train"))
   stop("Submission data must contain 2018-2023 training rows only.")
 if (anyNA(p$in_core) || any(p$in_core != 1) || anyDuplicated(p$battle_id))
   stop("Submission requires unique core training matchups.")
 positions <- fread(file.path("data", "chaser_position_at_ref.csv"))
 p$chaser_position_at_ref <- align_positions(p, positions)
 p
}

align_positions <- function(pairs, positions) {
  if (anyNA(pairs$battle_id) || anyNA(positions$battle_id) || anyDuplicated(pairs$battle_id) ||
      anyDuplicated(positions$battle_id) || !setequal(pairs$battle_id, positions$battle_id))
    stop("Reference positions must cover every training battle_id exactly once.")
  position <- positions$chaser_position_at_ref
  if (!is.numeric(position) || any(!is.finite(position) | position < 1 | position != floor(position)))
    stop("Reference positions must be positive whole-number race positions.")
  position[match(pairs$battle_id, positions$battle_id)]
}

DEFAULT_MODEL <- "final_position_v2"
SPECS[[DEFAULT_MODEL]] <- SPECS$final_v1
SPECS[[DEFAULT_MODEL]]$model_id <- DEFAULT_MODEL
SPECS[[DEFAULT_MODEL]]$numeric[SPECS$final_v1$numeric == "cars_between_at_ref"] <- "chaser_position_at_ref"
EXPLORER_MODELS <- c(final_position_v2 = "Position-based model",
                     primary_v1 = "Primary model (no pace or temperature)",
                     baseline_gap_v1 = "Gap only")
EXPLORER_OUTCOMES <- c(success_common_h3 = "Ahead from your stop lap + 4 through 3 more laps (common lap)",
                       success_h3 = "Ahead from the later out-lap through 3 more laps (primary)")
DELAY_LABELS <- c(d1 = "1 lap later", d23 = "2 or 3 laps later")
CAR_GROUPS <- c("0", "1", "2+")
car_group <- function(count) ifelse(count >= 2, "2+", as.character(count))
car_group_label <- function(group) ifelse(group == "1", "1 car", paste(group, "cars"))

# The inputs a person can move, in the words the app shows. `step` is the slider step;
# `integer` inputs take whole numbers. Plain-pair values and slider ranges come from the data.
FEATURES <- data.table(
  column = c("tyre_age_diff", "recent_pace_diff_sec", "cars_between_at_ref", "chaser_position_at_ref", "rejoin_traffic_cars",
             "circuit_pitlane_median_sec", "overtaking_difficulty", "track_temp_c"),
  label = c("Tyre age difference (laps)", "Recent pace difference (s per lap)",
            "Exact car count (primary model)", "Chaser position before pitting", "Cars you would rejoin into",
            "Pit-lane time at the circuit (s)", "Passes per car-lap at the circuit",
            "Track temperature (deg C)"),
  help = c("Your tyre age minus the rival's. Positive: your tyres are older.",
           "Your median lap time minus the rival's over the last three laps. Positive: you have been slower.",
           "Cars crossing the line between you and the rival on the lap before you stop.",
           "Your race position on the lap used to measure the starting gap.",
           "Cars projected to be within 2 s ahead of where you rejoin after your stop (rival not counted).",
           "Median elapsed time between pit entry and exit, including the stop. This is not net time lost against staying on track.",
           "Green-flag position changes per car-lap at this circuit. Higher means passing is easier.",
           "Track temperature on the lap before you stop."),
  step = c(1, 0.05, 1, 1, 1, 0.1, 0.001, 1),
  integer = c(TRUE, FALSE, TRUE, TRUE, TRUE, FALSE, FALSE, FALSE)
)

#' Training rows with a known outcome (2018-2023 core pairs). Held-out outcomes are
#' already blank, and these rows are all from the training split anyway.
explorer_rows <- function(pairs, outcome) {
  core <- training_core(pairs)
  core[!is.na(core[[outcome]])]
}

#' Fit each selectable model for every outcome once at start-up, and keep
#' what the app needs: the fit, the plain-pair profile, the supported gaps per delay
#' group, slider ranges, and the observed training pairs for the "how often" line.
build_explorer <- function(pairs = read_pairs(), model_ids = names(EXPLORER_MODELS)) {
  fits <- list()
  for (oc in names(EXPLORER_OUTCOMES)) {
    rows <- explorer_rows(pairs, oc)
    plain <- grid_profile(rows, 1, "d1")
    plain$chaser_position_at_ref <- round(median(rows$chaser_position_at_ref))
    ranges <- FEATURES[, {
      v <- as.numeric(rows[[column]]); v <- v[!is.na(v)]
      # Counts of cars run over everything seen; the rest over the middle 98%, so a
      # handful of extreme pairs (tyre gaps of 25 laps) do not stretch the slider.
      whole <- column %in% c("cars_between_at_ref", "chaser_position_at_ref", "rejoin_traffic_cars")
      if (column == "chaser_position_at_ref") v <- pairs$chaser_position_at_ref
      inner <- rows[[column]]
      lo <- if (whole) min(v) else quantile(v, 0.01, names = FALSE)
      hi <- if (whole) max(v) else quantile(v, 0.99, names = FALSE)
      .(min = floor(lo / step) * step, max = ceiling(hi / step) * step,
        p05 = quantile(inner, 0.05, na.rm = TRUE, names = FALSE), p10 = quantile(inner, 0.10, na.rm = TRUE, names = FALSE),
        p90 = quantile(inner, 0.90, na.rm = TRUE, names = FALSE), p95 = quantile(inner, 0.95, na.rm = TRUE, names = FALSE),
        plain = plain[[column]])
    }, by = column]
    support <- rows[, .(lo = min(gap_before_sec), hi = max(gap_before_sec)), by = delay_group]
    fits[[oc]] <- list(
      models = lapply(setNames(model_ids, model_ids),
                      function(id) fit_model(SPECS[[id]], rows, oc)),
      plain = plain, ranges = ranges, support = support,
      observed = training_core(pairs)[, .(gap_before_sec, delay_group, event_id,
                                          cars_group = car_group(cars_between_at_ref), outcome = get(oc))],
      n_pairs = nrow(rows), n_races = uniqueN(rows$event_id))
  }
  fits
}

#' A scenario row: the plain pair with the given gap, delay group and feature values.
scenario_rows <- function(ex, outcome, gaps, group, values = list()) {
  prof <- copy(ex[[outcome]]$plain)[rep(1, length(gaps))]
  prof[, `:=`(gap_before_sec = gaps, delay_group = group)]
  for (col in names(values)) prof[[col]] <- as.numeric(values[[col]])
  prof
}

#' Chance of success for a new race (the race intercept integrated out), with an
#' approximate 95% range from the fit's standard errors (delta method on the linear
#' predictor; the race SD is held at its estimate).
predict_with_range <- function(m, rows) {
  X <- design_matrix(m$design, rows)
  eta <- drop(X %*% m$beta)
  k <- length(m$beta)
  se <- if (is.null(m$cov)) rep(NA_real_, length(eta)) else
    sqrt(pmax(rowSums((X %*% m$cov[1:k, 1:k, drop = FALSE]) * X), 0))
  integrate <- function(e) if (m$sigma <= 0) plogis(e) else drop(plogis(outer(e, m$sigma * GH$z, "+")) %*% GH$w)
  data.table(p = integrate(eta), lo = integrate(eta - 1.96 * se), hi = integrate(eta + 1.96 * se))
}

#' Gaps the model was fitted on for a delay group, on the report's 0.1 s grid.
supported_gaps <- function(ex, outcome, group) {
  s <- ex[[outcome]]$support[delay_group == group]
  GAPS[GAPS >= s$lo & GAPS <= s$hi]
}

#' The curve over the supported gaps for one delay group, and its 50% and 25% points
#' (same interpolation as the report's window).
scenario_curve <- function(ex, outcome, model_id, group, values = list()) {
  gaps <- supported_gaps(ex, outcome, group)
  m <- ex[[outcome]]$models[[model_id]]
  out <- cbind(data.table(gap_sec = gaps, delay_group = group),
               predict_with_range(m, scenario_rows(ex, outcome, gaps, group, values)))
  statuses <- lapply(c(p50 = 0.50, p25 = 0.25), function(t) crossing_status(gaps, out$p, t))
  attr(out, "crossings") <- vapply(statuses, function(s) s$x, numeric(1))
  attr(out, "crossing_status") <- vapply(statuses, function(s) s$status, character(1))
  out
}

#' One point: the chance at a single gap.
scenario_point <- function(ex, outcome, model_id, gap, group, values = list()) {
  predict_with_range(ex[[outcome]]$models[[model_id]], scenario_rows(ex, outcome, gap, group, values))
}

#' What moves the chance: each input in turn set to its 10th and 90th training
#' percentile, everything else as the person has it.
feature_swings <- function(ex, outcome, model_id, gap, group, values) {
  used <- ex[[outcome]]$models[[model_id]]$spec$numeric
  r <- ex[[outcome]]$ranges[column %in% used]
  if (!nrow(r)) return(data.table())
  rbindlist(lapply(seq_len(nrow(r)), function(i) {
    col <- r$column[i]
    at <- function(v) { vv <- values; vv[[col]] <- v; scenario_point(ex, outcome, model_id, gap, group, vv)$p }
    limits <- c(r$p10[i], r$p90[i])
    if (col == "chaser_position_at_ref") limits <- round(limits)
    data.table(column = col, label = FEATURES[column == col, label],
               low_value = limits[1], high_value = limits[2],
               p_low = at(limits[1]), p_high = at(limits[2]),
               p_now = scenario_point(ex, outcome, model_id, gap, group, values)$p)
  }))
}

#' How often it happened in training: pairs with this delay group and a gap within
#' `width` seconds of the chosen one, and how many kept the place.
observed_near <- function(ex, outcome, gap, group, cars, width = 0.5) {
  o <- ex[[outcome]]$observed
  near <- o[delay_group == group & cars_group == cars & abs(gap_before_sec - gap) <= width]
  known <- !is.na(near$outcome)
  list(n = sum(known), total = nrow(near), missing = sum(!known),
       races = uniqueN(near$event_id[known]), kept = sum(near$outcome[known] == 1),
       lo = gap - width, hi = gap + width)
}

training_support <- function(ex, outcome, group) {
  known <- ex[[outcome]]$observed[delay_group == group & !is.na(outcome)]
  bands <- sprintf("%d\u2013%d s", 0:5, 1:6)
  gap <- cut(known$gap_before_sec, 0:6, labels = bands, include.lowest = TRUE)
  stopifnot(!anyNA(gap))
  table(gap, factor(known$cars_group, levels = CAR_GROUPS))
}

# A threshold has a simple verbal interpretation only if the entire curve supports it.
crossing_description <- function(curve, key) {
  x <- attr(curve, "crossings")[[key]]
  if (is.finite(x)) return(sprintf("%.2f s", x))
  status <- attr(curve, "crossing_status")[[key]]
  threshold <- c(p50 = 0.5, p25 = 0.25)[[key]]
  if (identical(status, "flat_at_threshold")) return("flat at threshold")
  if (identical(status, "multiple_downward_crossings")) return("ambiguous: multiple crossings")
  if (all(curve$p < threshold)) return("below throughout support")
  if (all(curve$p > threshold)) return("above throughout support")
  "no unique downward crossing"
}

# This controls both plots and threshold tiles: delay comparisons require one clock.
comparison_groups <- function(outcome, selected_group) {
  if (outcome == "success_common_h3") c("d1", "d23") else selected_group
}
