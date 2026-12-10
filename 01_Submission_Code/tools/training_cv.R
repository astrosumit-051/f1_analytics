# Reproduce the training diagnostics from the submission folder. Pass --write to refresh the CSVs.
source("model.R")
pairs <- read_pairs()
models <- c("baseline_gap_v1", "final_v1", DEFAULT_MODEL)
log_loss <- function(y, p) {
  p <- pmin(pmax(p, 1e-15), 1 - 1e-15)
  -mean(y * log(p) + (1 - y) * log1p(-p))
}
scores <- function(rows, outcome) {
  y <- rows[[outcome]]
  rbindlist(lapply(models, function(id) {
    p <- rows[[id]]
    data.table(outcome = outcome, model_id = id, scored_matchups = nrow(rows),
               races = uniqueN(rows$event_id), log_loss = log_loss(y, p), brier = mean((p - y)^2))
  }))
}
results <- lapply(names(EXPLORER_OUTCOMES), function(outcome) {
  rows <- copy(explorer_rows(pairs, outcome))
  for (id in models) {
    p <- rep(NA_real_, nrow(rows))
    for (season in 2018:2023) {
      held_out <- rows$year == season
      fit <- fit_model(SPECS[[id]], rows[!held_out], outcome)
      if (!fit$converged) stop(sprintf("Fit failed for %s, %s, fold %d.", id, outcome, season))
      p[held_out] <- predict_model(fit, rows[held_out])
    }
    stopifnot(all(is.finite(p)))
    set(rows, j = id, value = p)
  }
  list(pooled = scores(rows, outcome),
       by_season = rbindlist(lapply(2018:2023, function(season)
         cbind(season = season, scores(rows[year == season], outcome)))))
})
pooled <- rbindlist(lapply(results, `[[`, "pooled"))
by_season <- rbindlist(lapply(results, `[[`, "by_season"))
print(pooled)

# Check the reproduced original and baseline fits against the saved training results.
original <- fread("data/validation/season_cv.csv")[model_id %in% models[1:2]]
reproduced <- pooled[model_id %in% models[1:2]]
stopifnot(nrow(reproduced) == nrow(original))
comparison <- merge(original, reproduced, by = c("outcome", "model_id"), suffixes = c(".saved", ".new"))
stopifnot(nrow(comparison) == 4L, all(comparison$pairs == comparison$scored_matchups),
          all(comparison$races.saved == comparison$races.new),
          max(abs(comparison$log_loss.saved - comparison$log_loss.new)) < 5e-6,
          max(abs(comparison$brier.saved - comparison$brier.new)) < 5e-6)

for (name in c("pooled", "by_season")) {
  path <- file.path("data", "validation", paste0("position_cv_", name, ".csv"))
  values <- get(name)
  if ("--write" %in% commandArgs(TRUE)) fwrite(values, path, eol = "\n")
  difference <- all.equal(as.data.frame(values), as.data.frame(fread(path)), tolerance = 1e-10)
  if (!isTRUE(difference)) stop(paste(name, difference))
}
cat("TRAINING CROSS-VALIDATION REPRODUCED\n")
