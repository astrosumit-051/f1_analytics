# model.R: everything the explorer app computes, kept out of the interface so it can
# be tested on its own (R/explorer/test_explorer.R).
#
# The app refits the same models as R/04_window.R on the same 2018-2023 training rows,
# with the same code (R/03_model.R), so with every input at its "plain pair" value it
# reproduces R/output/app/window_grid.csv. It never reads a 2024, 2025 or 2026 outcome:
# read_pairs() blanks them as it reads the file, and only training rows are fitted.

if (!exists("ROOT")) source(Find(file.exists, file.path(c(".", "..", "../.."), "R", "setup.R")))
source(file.path(ROOT, "R", "04_window.R"))

EXPLORER_MODELS <- c(final_v1 = "Final model (all inputs)",
                     primary_v1 = "Primary model (no pace or temperature)",
                     baseline_gap_v1 = "Gap only")
EXPLORER_OUTCOMES <- c(success_common_h3 = "Ahead from your stop lap + 4 through 3 more laps (common lap)",
                       success_h3 = "Ahead from the later out-lap through 3 more laps (primary)")

# The inputs a person can move, in the words the app shows. `step` is the slider step;
# `integer` inputs take whole numbers. Plain-pair values and slider ranges come from the data.
FEATURES <- data.table(
  column = c("tyre_age_diff", "recent_pace_diff_sec", "cars_between_at_ref", "rejoin_traffic_cars",
             "circuit_pitlane_median_sec", "overtaking_difficulty", "track_temp_c"),
  label = c("Tyre age difference (laps)", "Recent pace difference (s per lap)",
            "Cars between you and the rival", "Cars you would rejoin into",
            "Pit-lane time at the circuit (s)", "Passes per car-lap at the circuit",
            "Track temperature (deg C)"),
  help = c("Your tyre age minus the rival's. Positive: your tyres are older.",
           "Your median lap time minus the rival's over the last three laps. Positive: you have been slower.",
           "Cars crossing the line between you and the rival on the lap before you stop.",
           "Cars projected to be within 2 s ahead of where you rejoin after your stop (rival not counted).",
           "Median elapsed time between pit entry and exit, including the stop. This is not net time lost against staying on track.",
           "Green-flag position changes per car-lap at this circuit. Higher means passing is easier.",
           "Track temperature on the lap before you stop."),
  step = c(1, 0.05, 1, 1, 0.1, 0.001, 1),
  integer = c(TRUE, FALSE, TRUE, TRUE, FALSE, FALSE, FALSE),
  # Train-only checks (analysis/sensitivity/model_checks.py, issue #76): the rival's
  # delay, recent pace and the gap hold up; cars between is real but a step at 2 cars;
  # the other five are not confirmed (95% intervals cross zero).
  evidence = c("weak", "supported", "step", "weak", "weak", "weak", "weak"),
  # Highest value a slider offers. Training pairs with 4 to 9 cars between are few (23)
  # and the model's straight-line effect runs away there (93% at 9 cars, 1 s).
  cap = c(NA, NA, 3, NA, NA, NA, NA)
)

#' Label shown next to an input whose effect the training data do not confirm.
WEAK_TAG <- "weak evidence"

#' Training rows with a known outcome (2018-2023 core pairs). Held-out outcomes are
#' already blank, and these rows are all from the training split anyway.
explorer_rows <- function(pairs, outcome) {
  core <- training_core(pairs)
  core[!is.na(core[[outcome]])]
}

#' Fit every model for every outcome once, at start-up (about two seconds), and keep
#' what the app needs: the fit, the plain-pair profile, the supported gaps per delay
#' group, slider ranges, and the observed training pairs for the "how often" line.
build_explorer <- function(pairs = read_pairs()) {
  fits <- list()
  for (oc in names(EXPLORER_OUTCOMES)) {
    rows <- explorer_rows(pairs, oc)
    plain <- grid_profile(rows, 1, "d1")
    ranges <- FEATURES[, {
      v <- as.numeric(rows[[column]]); v <- v[!is.na(v)]
      # Counts of cars run over everything seen; the rest over the middle 98%, so a
      # handful of extreme pairs (tyre gaps of 25 laps) do not stretch the slider.
      whole <- column %in% c("cars_between_at_ref", "rejoin_traffic_cars")
      lo <- if (whole) min(v) else quantile(v, 0.01, names = FALSE)
      hi <- if (whole) max(v) else quantile(v, 0.99, names = FALSE)
      if (!is.na(cap)) hi <- min(hi, cap)
      .(min = floor(lo / step) * step, max = ceiling(hi / step) * step,
        p05 = quantile(v, 0.05, names = FALSE), p10 = quantile(v, 0.10, names = FALSE),
        p90 = quantile(v, 0.90, names = FALSE), p95 = quantile(v, 0.95, names = FALSE),
        plain = plain[[column]])
    }, by = column]
    support <- rows[, .(lo = min(gap_before_sec), hi = max(gap_before_sec)), by = delay_group]
    models <- lapply(setNames(names(EXPLORER_MODELS), names(EXPLORER_MODELS)),
                     function(id) fit_model(SPECS[[id]], rows, oc))
    fits[[oc]] <- list(
      models = models,
      plain = plain, ranges = ranges, support = support,
      neighbours = lapply(models, function(m) neighbour_reference(rows, m$spec$numeric)),
      observed = training_core(pairs)[, c("gap_before_sec", "delay_group", "event_id", oc), with = FALSE],
      observed_all = rows[, .(gap_before_sec, cars_between_at_ref)],
      n_pairs = nrow(rows), n_races = uniqueN(rows$event_id))
  }
  fits
}

#' What "never seen" means for a model's inputs: the training pairs on the gap and the
#' model's features, each scaled by its training SD, and the distance from each pair to
#' its nearest other pair. A setting further from every training pair than 99% of
#' pairs are from their nearest neighbour is a combination the data never covered, even
#' when each slider on its own is in range.
neighbour_reference <- function(rows, features) {
  cols <- c("gap_before_sec", features)
  M <- sapply(cols, function(col) { v <- as.numeric(rows[[col]]); v[is.na(v)] <- median(v, na.rm = TRUE); v })
  centre <- colMeans(M); scale <- apply(M, 2, sd); scale[!is.finite(scale) | scale == 0] <- 1
  Z <- sweep(sweep(M, 2, centre), 2, scale, "/")
  D <- as.matrix(dist(Z)); diag(D) <- Inf
  list(cols = cols, centre = centre, scale = scale, Z = Z, limit = unname(quantile(apply(D, 1, min), 0.99)))
}

#' Distance from a setting to the nearest training pair, in the units above, and the
#' limit it is compared with.
nearest_pair <- function(ex, outcome, model_id, gap, values = list()) {
  ref <- ex[[outcome]]$neighbours[[model_id]]
  x <- vapply(ref$cols, function(col) {
    if (col == "gap_before_sec") return(gap)
    as.numeric(if (is.null(values[[col]])) ex[[outcome]]$plain[[col]] else values[[col]])
  }, numeric(1))
  z <- (x - ref$centre) / ref$scale
  list(distance = sqrt(min(colSums((t(ref$Z) - z)^2))), limit = ref$limit)
}

#' Most cars between seen in training pairs within `width` seconds of a gap.
max_cars_near <- function(ex, outcome, gap, width = 0.5) {
  o <- ex[[outcome]]$observed_all
  v <- o[abs(gap_before_sec - gap) <= width, cars_between_at_ref]
  if (length(v)) max(v) else NA_integer_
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

#' The response the person picks (1, 2 or 3 laps later) as the model's delay group.
delay_group_of <- function(laps) if (as.integer(laps) == 1) "d1" else "d23"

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
    data.table(column = col, label = FEATURES[column == col, label],
               low_value = r$p10[i], high_value = r$p90[i],
               p_low = at(r$p10[i]), p_high = at(r$p90[i]),
               p_now = scenario_point(ex, outcome, model_id, gap, group, values)$p)
  }))
}

#' How often it happened in training: pairs with this delay group and a gap within
#' `width` seconds of the chosen one, and how many kept the place.
observed_near <- function(ex, outcome, gap, group, width = 0.5) {
  o <- ex[[outcome]]$observed
  near <- o[delay_group == group & abs(gap_before_sec - gap) <= width]
  known <- !is.na(near[[outcome]])
  list(n = sum(known), total = nrow(near), missing = sum(!known),
       races = uniqueN(near$event_id[known]), kept = sum(near[[outcome]][known] == 1),
       lo = gap - width, hi = gap + width)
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
