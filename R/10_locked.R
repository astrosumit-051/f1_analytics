# 10_locked.R: the 2025 and 2026 results, read from the saved locked runs.
#
# The locked 2025 test (issue #19) and the 2026 transfer check (issue #20) ran once,
# in Python, on 27 November 2026, from predictions frozen before any 2025 or 2026
# outcome was read. They must not run again (CLAUDE.md, DECISIONS D-017). So this
# step computes no score. It:
#   1. checks that every saved locked file still has the SHA-256 hash its receipt
#      recorded, and that the receipt's inputs are the committed pairs and frozen files;
#   2. checks that the R refit on 2018-2024 (R/09_tune_freeze.R) gives the same
#      predictions for every core pair as the frozen Python file, so the saved scores
#      are also the R model's scores (predictions only; no outcome is read);
#   3. copies the saved scores into one table for the R figures and report.

if (!exists("ROOT")) source(Find(file.exists, file.path(c(".", "..", "../.."), "R", "setup.R")))

LOCKED_OUT <- file.path(R_OUT, "locked")
LOCKED_DIR <- file.path(ROOT, "evaluation", "locked_results")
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
  hashes <- rbind(verify_receipt("test"), verify_receipt("transfer"))
  write_table(hashes, file.path(LOCKED_OUT, "receipt_check.csv"))
  msg("locked runs: %d of %d recorded files unchanged since the single run", sum(hashes$unchanged), nrow(hashes))
  if (file.exists(file.path(R_OUT, "frozen", "predictions.csv"))) {
    same <- compare_frozen_predictions()
    write_table(same, file.path(LOCKED_OUT, "frozen_predictions_check.csv"))
    msg("R refit on 2018-2024: %d of %d frozen predictions identical to 6 decimals (largest difference %.1e)",
        sum(same$identical_to_6_decimals), sum(same$rows), max(same$largest_difference))
  }
  scores <- locked_scores()
  write_table(scores, file.path(LOCKED_OUT, "heldout_scores.csv"))
  invisible(scores)
}

if (sys.nframe() == 0) invisible(run_locked())
