# run_all.R: rebuild every R result from the raw snapshot, in order.
#
#     Rscript R/run_all.R <path to F1_Pit_Wall_2018_2026>
#
# The raw folder is never committed (CLAUDE.md); pass its path. Each step is a file
# in R/ that can also run on its own. A clean run with R_CORES=3 took 40 minutes, most
# of it whole-race bootstrap refits; set R_CORES to change the number of processes
# (results do not depend on it, because every random draw is made before fitting).
#
# Holdout rules (DECISIONS D-017): read_pairs() blanks every 2025 and 2026 outcome as
# it reads the file, and every 2024 outcome except in step 9. No step scores 2025 or
# 2026; step 10 reads the saved locked results and checks their hashes.

args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 1) stop("usage: Rscript R/run_all.R <path to F1_Pit_Wall_2018_2026>")
raw <- normalizePath(args[1], mustWork = TRUE)
source(Find(file.exists, file.path(c(".", "..", "../.."), "R", "setup.R")))
started <- Sys.time()
step <- function(label, expr) {
  t0 <- Sys.time(); msg("\n== %s", label)
  force(expr)
  msg("   (%.1f min)", as.numeric(difftime(Sys.time(), t0, units = "mins")))
}

step("1. Pairs and no-response records from the raw laps", { source(file.path(ROOT, "R", "01_pairs.R")); run_pairs(raw) })
step("2. Decision-time features and the 2024 candidate terms", { source(file.path(ROOT, "R", "02_features.R")); run_features(raw) })
pairs <- read_pairs()                                  # 2024-2026 outcomes blanked from here on
step("3. Model fits, the training window and the lme4 cross-check", {
  source(file.path(ROOT, "R", "04_window.R"))
  run_training_fits(pairs); for (oc in GRID_OUTCOMES) run_training_window(pairs, oc); run_lme4_check(pairs)
})
step("4. Whole-race bootstrap of the window (1,000 draws per outcome)", {
  source(file.path(ROOT, "R", "05_bootstrap.R"))
  for (oc in c("success_common_h3", "success_h3")) bootstrap_window(pairs, oc)
  write_app_window()                                   # the grid the Shiny app in demo/ reads
})
step("5. Training-season sensitivity checks", { source(file.path(ROOT, "R", "06_sensitivity.R")); run_sensitivity(pairs) })
step("6. Observed rates by gap and extensions 1 to 4", { source(file.path(ROOT, "R", "07_extensions.R")); run_extensions(pairs) })
step("6b. Extension 8: car and driver strength (needs the raw laps)", { source(file.path(ROOT, "R", "13_car_driver.R")); run_car_driver(raw, pairs) })
step("7. Checks that need the raw laps", { source(file.path(ROOT, "R", "08_raw_checks.R")); run_raw_checks(raw, pairs) })
step("8. Monte Carlo simulation", { source(file.path(ROOT, "R", "11_simulate.R")); run_simulation(pairs) })
step("9. The 2024 selection and the 2018-2024 freeze refit (reads 2024 outcomes)", {
  source(file.path(ROOT, "R", "09_tune_freeze.R"))
  tune_pairs <- read_pairs(keep_tune = TRUE)
  run_tuning(tune_pairs); run_freeze(tune_pairs)
})
step("10. The locked 2025 and 2026 results, read from the saved files", { source(file.path(ROOT, "R", "10_locked.R")); run_locked() })
step("11. Figures", { source(file.path(ROOT, "R", "12_figures.R")); run_figures(raw) })
step("12. Every R table against the committed Python one", { source(file.path(ROOT, "R", "verify.R")); run_verify() })
msg("\nAll steps done in %.0f minutes. Results are in R/output/.", as.numeric(difftime(Sys.time(), started, units = "mins")))
