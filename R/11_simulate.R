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

if (!exists("ROOT")) source(Find(file.exists, file.path(c(".", "..", "../.."), "R", "setup.R")))
source(file.path(ROOT, "R", "03_model.R"))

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

if (sys.nframe() == 0) {
  args <- commandArgs(trailingOnly = TRUE)
  s <- run_simulation()
  mc <- monte_carlo_500(s$model, s$train)
  for (g in names(mc)) msg("500 cycles at %s s: held in %d (%.1f%%), mean chance %.1f%%", g, sum(mc[[g]]$y),
                           100 * mean(mc[[g]]$y), 100 * mean(mc[[g]]$p))
}
