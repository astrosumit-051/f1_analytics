# 13_car_driver.R: extension 8, car and driver strength (issue #66).
#
#     Rscript R/13_car_driver.R <path to F1_Pit_Wall_2018_2026>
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

if (!exists("ROOT")) source(Find(file.exists, file.path(c(".", "..", "../.."), "R", "setup.R")))
source(file.path(ROOT, "R", "05_bootstrap.R"))   # model fits, grid profile, crossings, q025/q975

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
  source(file.path(ROOT, "R", "12_figures.R"))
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

if (sys.nframe() == 0) {
  args <- commandArgs(trailingOnly = TRUE)
  if (length(args) != 1) stop("usage: Rscript R/13_car_driver.R <path to F1_Pit_Wall_2018_2026>")
  print(run_car_driver(normalizePath(args[1], mustWork = TRUE)))
}
