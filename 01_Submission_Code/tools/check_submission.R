# Run through launch.R --check. This verifies calculations and Shiny outputs with saved evidence.
app <- new.env(parent = globalenv())
sys.source("app.R", envir = app)
checks <- character()
check <- function(condition, name) {
  if (!isTRUE(condition)) stop("Failed: ", name, call. = FALSE)
  checks <<- c(checks, name)
  cat("PASS", name, "\n")
}
pairs <- app$read_pairs()
original <- data.table::fread("data/pairs_train.csv")
positions <- data.table::fread("data/chaser_position_at_ref.csv")
check(nrow(pairs) == 564L && identical(pairs[, names(original), with = FALSE], original),
      "All 564 training IDs and original columns match, in order")
check(sum(!is.na(pairs$success_common_h3)) == 449L && sum(!is.na(pairs$success_h3)) == 473L,
      "Known outcomes: 449 common-lap, 473 primary")
check(identical(pairs$chaser_position_at_ref, app$align_positions(pairs, positions[nrow(positions):1L])),
      "Reference positions match by ID even when the lookup is shuffled")
check(inherits(try(app$align_positions(pairs, positions[-1]), silent = TRUE), "try-error") &&
        inherits(try(app$align_positions(pairs, rbind(positions, positions[1])), silent = TRUE), "try-error"),
      "The position join rejects missing or duplicated IDs")
old <- app$SPECS$final_v1
revised <- app$SPECS[[app$DEFAULT_MODEL]]
check(identical(old[setdiff(names(old), c("model_id", "numeric"))],
                revised[setdiff(names(revised), c("model_id", "numeric"))]) &&
        identical(setdiff(old$numeric, revised$numeric), "cars_between_at_ref") &&
        identical(setdiff(revised$numeric, old$numeric), "chaser_position_at_ref"),
      "Only the position predictor changes in the revised specification")
check(!app$DEFAULT_MODEL %in% app$BOOT$model_id, "Revised model cannot display the original bootstrap intervals")
original_fit <- app$build_explorer(pairs, "final_v1")

for (oc in names(app$EXPLORER_OUTCOMES)) {
  for (id in c("final_v1", "baseline_gap_v1")) for (group in names(app$DELAY_LABELS)) {
    curve <- app$scenario_curve(if (id == "final_v1") original_fit else app$EX, oc, id, group)
    grid <- app$BOOT
    saved <- grid[grid$model_id == id & grid$outcome == oc & grid$delay_group == group]
    check(identical(curve$gap_sec, saved$gap_sec) && max(abs(curve$p - saved$p_success)) < 5e-6,
          paste("Saved training curve reproduced", oc, id, group))
  }
  for (group in names(app$DELAY_LABELS)) {
    for (cars in app$CAR_GROUPS) {
      expected <- pairs[pairs$delay_group == group & app$car_group(pairs$cars_between_at_ref) == cars]
      counts <- app$training_support(app$EX, oc, group)
      check(identical(rownames(counts), sprintf("%d\u2013%d s", 0:5, 1:6)) &&
              sum(counts[, cars]) == sum(!is.na(expected[[oc]])), paste("Training heatmap bands and counts", oc, group, cars))
    }
  }
  a <- app$scenario_point(app$EX, oc, app$DEFAULT_MODEL, 1, "d23", list(chaser_position_at_ref = 5))
  b <- app$scenario_point(app$EX, oc, app$DEFAULT_MODEL, 1, "d23", list(chaser_position_at_ref = 15))
  check(app$EX[[oc]]$models[[app$DEFAULT_MODEL]]$converged && all(is.finite(unlist(a))) && abs(a$p - b$p) > 1e-5,
        paste("Revised fit converges and chaser position changes the probability", oc))
}

shiny::testServer(app$server, {
  defaults <- setNames(lapply(app$FEATURES$column, app$slider_plain), app$FEATURES$column)
  do.call(session$setInputs, c(list(gap = 3.5, response = "d23", model = app$DEFAULT_MODEL,
                                   outcome = "success_common_h3", history_cars = "0"), defaults))
  before <- point()
  headline <- output$headline$html
  for (cars in app$CAR_GROUPS) {
    session$setInputs(history_cars = cars)
    expected <- app$observed_near(app$EX, "success_common_h3", 3.5, "d23", cars)
    check(expected$n > 0 && grepl(sprintf("%d successes in %d", expected$kept, expected$n), output$nearby_observed$html) &&
            identical(before, point()) && identical(headline, output$headline$html),
          paste("Nearby observed shows the selected car group's successes and denominator without changing the prediction", cars))
  }
  session$setInputs(gap = 0.1, history_cars = "2+")
  check(grepl("No comparable training matchups with a known outcome.", output$nearby_observed$html, fixed = TRUE),
        "Zero known matches shows the requested message")
  session$setInputs(gap = 3.5, history_cars = "0")
  check(identical(group(), "d23") && identical(point(), before) &&
          grepl("Rival pits 2 or 3 laps later", output$headline$html, fixed = TRUE),
        "Pooled response uses the existing d23 calculation and label")
  for (panel in c("headline", "crossings", "about", "curve", "swings")) {
    check(length(output[[panel]]) > 0, paste("Predictions renders", panel))
  }
  session$setInputs(outcome = "success_h3", response = "d1")
  check(length(curves()) == 1L && identical(group(), "d1"), "Primary outcome uses its own response clock")
  session$setInputs(model = "primary_v1", cars_between_at_ref = 0)
  primary <- point()$p
  session$setInputs(cars_between_at_ref = 2)
  check(abs(point()$p - primary) > 1e-5, "The alternate primary model retains its exact-car predictor")
  session$setInputs(model = "baseline_gap_v1")
  check(length(values()) == 0L && length(output$swings) > 0, "Gap-only model retains its original inputs")
})

evidence <- app$VALIDATION
missing <- app$validation_load(tempfile())
check(nrow(missing$scores) == 0L && nrow(missing$receipt) == 0L && is.na(missing$fingerprint),
      "Missing evaluation evidence leaves the prediction and replay app usable")
for (oc in names(app$VALIDATION_OUTCOMES)) for (season in names(app$VALIDATION_SEASONS)) {
  scored <- app$validation_rows(evidence$scores, oc, season = season)
  bins <- app$validation_rows(evidence$bins, oc, season = season)
  intervals <- app$validation_rows(evidence$intervals, oc, season = season)
  comparison <- app$validation_comparison(scored, intervals)
  check(nrow(comparison$table) == 2L && all(comparison$table[["95% interval"]] != "Unavailable"),
        paste("Saved same-cohort score comparison and paired intervals", oc, season))
  for (id in names(app$VALIDATION_MODELS)) {
    x <- app$validation_rows(bins, oc, id)
    s <- app$validation_rows(scored, oc, id)
    check(sum(x$n) == s$scored_pairs && abs(weighted.mean(x$mean_prediction, x$n) - s$mean_prediction) < 1e-10 &&
            abs(weighted.mean(x$observed_rate, x$n) - s$observed_rate) < 1e-10,
          paste("Saved calibration bins reconcile to summary cards", oc, season, id))
  }
}
no_intervals <- app$validation_comparison(app$validation_rows(evidence$scores, "success_common_h3", season = "test"),
                                          data.frame())
check(all(no_intervals$table[["95% interval"]] == "Unavailable"), "Missing intervals leave the saved score comparison available")

path <- "www/Pit_Wall_Assistant.html"
html <- readChar(path, file.size(path), useBytes = TRUE)
check(length(list.files(".", "^Pit_Wall_Assistant[.]html$", recursive = TRUE)) == 1L &&
        !grepl('<script[^>]+src=|<link[^>]+href=|https?://(?!www[.]w3[.]org/2000/svg)', html, perl = TRUE),
      "One replay asset with no external requests")
embedded <- regmatches(html, regexpr('(?s)<script id="pitwall-data" type="application/json">.*?</script>', html, perl = TRUE))
json <- sub('^<script[^>]*>', '', sub('</script>$', '', embedded))
Encoding(json) <- "UTF-8"
replay <- jsonlite::fromJSON(json, simplifyVector = FALSE)
check(replay$meta$model == "final_v1" && replay$meta$outcome == "success_h3" && length(replay$battles) == 130L,
      "Replay identifies the frozen primary outcome and has all 130 battles")

if ("--write-receipt" %in% commandArgs(TRUE)) {
  receipt <- data.frame(check = checks, status = "Passed", date = format(Sys.time(), "%Y-%m-%d", tz = "America/New_York"),
                        fingerprint = app$validation_fingerprint(), total = length(checks))
  data.table::fwrite(receipt, "data/validation/verification.csv", eol = "\n")
}
cat(sprintf("SUBMISSION LAUNCH CHECK PASSED (%d checks)\n", length(checks)))
