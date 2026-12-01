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
})

cat(sprintf("ALL %d EXPLORER CHECKS PASSED\n", ok))
