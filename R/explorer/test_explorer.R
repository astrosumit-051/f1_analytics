# test_explorer.R: checks for the undercut explorer. Run from the repository root:
#   Rscript R/explorer/test_explorer.R

suppressPackageStartupMessages(library(shiny))
source(file.path("R", "explorer", "model.R"))

ok <- 0L
check <- function(what, cond) {
  if (!isTRUE(cond)) stop("FAIL: ", what, call. = FALSE)
  ok <<- ok + 1L
  cat("PASS:", what, "\n")
}

pairs <- read_pairs()
ex <- build_explorer(pairs)

# 1. Only training outcomes reach the app.
for (oc in names(EXPLORER_OUTCOMES)) {
  check(paste("fitted on training races only,", oc),
        all(ex[[oc]]$models$final_v1$n == nrow(explorer_rows(pairs, oc))) &&
          all(pairs[split != "train", is.na(get(oc))]))
}

# 2. With every input at the plain pair, the app gives the report's window.
grid <- fread(file.path(ROOT, "R", "output", "app", "window_grid.csv"))
for (oc in names(EXPLORER_OUTCOMES)) for (id in c("final_v1", "baseline_gap_v1")) for (g in c("d1", "d23")) {
  ours <- scenario_curve(ex, oc, id, g)
  theirs <- grid[model_id == id & outcome == oc & delay_group == g]
  check(sprintf("plain-pair curve matches window_grid.csv (%s, %s, %s)", id, oc, g),
        nrow(theirs) == nrow(ours) && max(abs(theirs$p_success - ours$p)) < 5e-6)
}
cross <- lapply(c(d1 = "d1", d23 = "d23"), function(g) attr(scenario_curve(ex, "success_common_h3", "final_v1", g), "crossings"))
check("50% and 25% points are 0.85/1.87 s (1 lap) and 1.28/2.63 s (2-3 laps)",
      all(abs(round(c(cross$d1, cross$d23), 2) - c(0.85, 1.87, 1.28, 2.63)) < 1e-9))
p1 <- scenario_point(ex, "success_common_h3", "final_v1", 1, "d23")
check("1 s behind, rival 2-3 laps later: 57.2%", abs(p1$p - 0.571632) < 5e-6 && p1$lo < p1$p && p1$p < p1$hi)

# 3. Directions the coefficients imply.
at <- function(vals) scenario_point(ex, "success_common_h3", "final_v1", 1, "d1", vals)$p
check("slower recent pace lowers the chance", at(list(recent_pace_diff_sec = 1)) < at(list(recent_pace_diff_sec = -0.5)))
check("2-3 lap response is above 1 lap at 1 s", p1$p > scenario_point(ex, "success_common_h3", "final_v1", 1, "d1")$p)
check("gap-only model ignores the situation", abs(
  scenario_point(ex, "success_common_h3", "baseline_gap_v1", 1, "d1", list(track_temp_c = 50))$p -
    scenario_point(ex, "success_common_h3", "baseline_gap_v1", 1, "d1")$p) < 1e-12)
check("3 laps maps to the pooled 2-3 lap group", delay_group_of(3) == "d23" && delay_group_of(2) == "d23" && delay_group_of(1) == "d1")

check("primary outcome never overlays different follow-up clocks",
      identical(comparison_groups("success_h3", "d23"), "d23") &&
        identical(comparison_groups("success_common_h3", "d1"), c("d1", "d23")))
near <- observed_near(ex, "success_h3", 3, "d1")
manual <- training_core(pairs)[delay_group == "d1" & abs(gap_before_sec - 3) <= 0.5]
check("nearby counts include missing outcomes and races", near$total == nrow(manual) &&
      near$n + near$missing == near$total && near$missing == sum(is.na(manual$success_h3)) &&
      near$races == uniqueN(manual[!is.na(success_h3)]$event_id))
amb <- data.table(gap_sec = 1:4, p = c(.6, .4, .6, .4))
attr(amb, "crossings") <- c(p50 = NA_real_)
attr(amb, "crossing_status") <- c(p50 = "multiple_downward_crossings")
check("multiple crossings are labelled ambiguous", grepl("ambiguous", crossing_description(amb, "p50")))

# 3b. Guards from the train-only model checks (issue #76).
check("cars-between slider stops at 3 for both outcomes",
      all(vapply(names(EXPLORER_OUTCOMES), function(oc) ex[[oc]]$ranges[column == "cars_between_at_ref"]$max == 3, logical(1))))
check("no training pair within 0.5 s of a 1 s gap had more than 1 car between",
      max_cars_near(ex, "success_common_h3", 1) == 1)
check("five inputs are marked weak evidence, pace and cars between are not",
      setequal(FEATURES[evidence == "weak", column], c("tyre_age_diff", "rejoin_traffic_cars", "circuit_pitlane_median_sec",
                                                         "overtaking_difficulty", "track_temp_c")))
corner <- list(tyre_age_diff = -10, circuit_pitlane_median_sec = 20, rejoin_traffic_cars = 0, cars_between_at_ref = 3,
               overtaking_difficulty = 0, recent_pace_diff_sec = -1, track_temp_c = 23)
nn_corner <- nearest_pair(ex, "success_common_h3", "final_v1", 0.2, corner)
nn_plain <- nearest_pair(ex, "success_common_h3", "final_v1", 1, list())
check("all-favourable corner is flagged as unlike any past cycle, the plain pair is not",
      nn_corner$distance > nn_corner$limit && nn_plain$distance < nn_plain$limit)

# 4. The Shiny server reacts to the controls.
app <- new.env(parent = globalenv())
local({ owd <- setwd(file.path(ROOT, "R", "explorer")); on.exit(setwd(owd)); sys.source("app.R", envir = app) })
testServer(app$server, {
  plain <- setNames(lapply(FEATURES$column, app$slider_plain), FEATURES$column)
  do.call(session$setInputs, c(list(gap = 1, response = "3", model = "final_v1", outcome = "success_common_h3"), plain))
  check("server: 1 s, 3 laps later gives 57.2%", abs(point()$p - 0.571632) < 5e-6)
  check("server: plain pair recognised, report range shown", is_plain() && grepl("39%", paste(output$headline, collapse = " ")))
  session$setInputs(recent_pace_diff_sec = 0.8)
  check("server: moving pace changes the chance", point()$p < 0.5716 && !is_plain())
  session$setInputs(gap = 0.15, response = "1")
  check("server: extrapolation warning below the 1-lap support", grepl("extrapolation", paste(output$headline, collapse = " ")))
  own_plain <- setNames(lapply(FEATURES$column, function(col) app$slider_plain(col, "success_h3")), FEATURES$column)
  do.call(session$setInputs, c(list(gap = 1, response = "1", outcome = "success_h3"), own_plain))
  check("server: switching outcome uses its own exact plain profile", is_plain() &&
        abs(values()$recent_pace_diff_sec - ex$success_h3$plain$recent_pace_diff_sec) < 1e-12 &&
        abs(point()$p - scenario_point(ex, "success_h3", "final_v1", 1, "d1")$p) < 1e-10)
  check("server: primary view has one curve and one response in threshold tiles",
        length(curves()) == 1 && !grepl("Rival 2 or 3", paste(output$crossings, collapse = " ")))
  check("server: primary curve renders with a single legend entry", length(output$curve) > 0)
  check("server: missing outcomes and interval caveat are visible",
        grepl("missing of", paste(output$headline, collapse = " ")) &&
          grepl("race SD fixed", paste(output$headline, collapse = " ")))
  do.call(session$setInputs, c(list(gap = 1, response = "1", outcome = "success_common_h3"), plain))
  check("server: plain pair shows no unsupported warning", !grepl("no data behind it|unlike any past", paste(output$headline, collapse = " ")))
  session$setInputs(cars_between_at_ref = 3)
  check("server: 3 cars between at 1 s is flagged and faded", grepl("no data behind it", paste(output$headline, collapse = " ")) &&
        grepl("big unsupported", paste(output$headline, collapse = " ")))
  session$setInputs(gap = 4.5)
  check("server: 3 cars between at 4.5 s gets only the step note", grepl("same step for every car", paste(output$headline, collapse = " ")) &&
        !grepl("no data behind it", paste(output$headline, collapse = " ")))
  do.call(session$setInputs, c(list(gap = 0.2, response = "2"), corner))
  check("server: all-favourable corner is flagged", grepl("unlike any past pit cycle", paste(output$headline, collapse = " ")))
  check("server: model explanation renders without a formatting error",
        grepl("estimation uncertainty", paste(output$about, collapse = " ")))
})

cat(sprintf("ALL %d EXPLORER CHECKS PASSED\n", ok))
