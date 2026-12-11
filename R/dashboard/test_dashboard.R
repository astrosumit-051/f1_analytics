# test_dashboard.R: checks for the dashboard's Pit Wall and Accuracy tabs (issues #79, #82).
# The What-if tab is checked by R/explorer/test_explorer.R; the Pit Wall data files by
# R/pitwall/test_pitwall.R.
#
#   Rscript R/dashboard/test_dashboard.R
#
# Reads only committed files. The Accuracy checks compare the screen with the saved
# locked scores; nothing is scored here.

suppressPackageStartupMessages(library(shiny))
if (!exists("ROOT")) source(Find(file.exists, file.path(c(".", "..", "../.."), "R", "setup.R")))

ok <- 0L
check <- function(what, cond) {
  if (!isTRUE(cond)) stop("FAIL: ", what, call. = FALSE)
  ok <<- ok + 1L
  cat("PASS:", what, "\n")
}
html_of <- function(x) paste(unlist(x), collapse = " ")

app <- new.env(parent = globalenv())
local({ owd <- setwd(file.path(ROOT, "R", "dashboard")); on.exit(setwd(owd)); sys.source("app.R", envir = app) })
ui <- html_of(as.character(app$ui))

# 1. One app, three tabs; the old explorer command starts the same app.
check("three tabs: Pit Wall, What-if, Accuracy",
      all(vapply(c('data-value="pitwall"', 'data-value="whatif"', 'data-value="accuracy"'), grepl, TRUE, x = ui, fixed = TRUE)))
shim <- readLines(file.path(ROOT, "R", "explorer", "app.R"))
check("R/explorer/app.R starts the dashboard", any(grepl('"dashboard", "app.R"', shim, fixed = TRUE)))

# 2. The Pit Wall tab is plain Shiny on R-written CSV files: no iframe, no HTML page, no JSON.
code_lines <- unlist(lapply(file.path(ROOT, "R", c("dashboard/app.R", "dashboard/pitwall_tab.R", "pitwall/pitwall_data.R")), readLines))
code <- paste(code_lines[!grepl("^\\s*#", code_lines)], collapse = "\n")   # code only, not comments
check("no iframe, no JSON and no standalone page behind the dashboard",
      !grepl("iframe", ui) && !grepl("json", code, ignore.case = TRUE) &&
        !length(list.files(file.path(ROOT, "R"), pattern = "\\.json$", recursive = TRUE, full.names = TRUE)[
          grepl("R/(dashboard|pitwall|explorer)/", list.files(file.path(ROOT, "R"), pattern = "\\.json$", recursive = TRUE, full.names = TRUE))]))
check("Pit Wall battle list is ordered by race and lap, not by result",
      identical(app$PW$battles$battle_id, app$PW$battles[order(round, ref_lap)]$battle_id) && !"success" %in% names(app$PW$battles))
check("Pit Wall reads results_2025.csv only in the Reveal card, for one battle",
      length(gregexpr("pitwall_result(", code, fixed = TRUE)[[1]]) == 1 && grepl("res <- pitwall_result(b$battle_id)", code, fixed = TRUE) &&
        grepl("if (revealed() && k == last) pw_result_card(", code, fixed = TRUE))

# 3. Accuracy reads only the saved locked results and the training summaries.
paths <- unlist(app$accuracy_paths(ROOT))
check("Accuracy reads only saved result files (no pairs table, no model fit)",
      all(file.exists(paths)) && !any(grepl("pairs.csv|derived", paths)) &&
        all(grepl("evaluation/locked_results|R/output/(locked|coverage|models|tuning|sensitivity)/", paths)))
scores <- fread(file.path(ROOT, "R", "output", "locked", "heldout_scores.csv"))
fin <- function(oc, sp) scores[model_id == "final_v1" & outcome == oc & split == sp]
check("locked 2025 primary score is the reported one (23.4% predicted, 16.7% happened, 114 pairs)",
      abs(fin("success_h3", "test")$mean_prediction - 0.234) < 5e-4 && abs(fin("success_h3", "test")$observed_rate - 1 / 6) < 1e-9 &&
        fin("success_h3", "test")$scored_pairs == 114)

testServer(app$server, {
  # Pit Wall: the featured Las Vegas battle, before and after Reveal.
  lv <- "2025_22:hamilton:29:hulkenberg:30"
  session$flushReact()                       # the start-up observer picks the first battle
  check("Pit Wall opens on the first battle", pw$bid() == app$PW$battles$battle_id[1])
  pw$choose(lv); session$flushReact()
  b <- app$PW$battles[battle_id == lv]
  check("Pit Wall starts a few laps before the call, with no result shown",
        pw$lap() == b$ref_lap - 6 && !grepl("What happened", html_of(output$pw_call)))
  pw$set_lap(b$ref_lap); session$flushReact()
  call <- html_of(output$pw_call)
  check("decision lap shows the frozen chance (82%, box now), the rival split and the rough note",
        grepl(">82%<", call, fixed = TRUE) && grepl("BOX NOW", call) && grepl("Rough estimate", call) && grepl("Real call", call))
  check("feature tiles render without cars between (D-023), and the lap chart renders",
        grepl("Pace, last 3 laps", html_of(output$pw_feats)) && !grepl("Cars between", html_of(output$pw_feats)) && length(output$pw_chart) > 0 &&
          length(output$pw_strip) > 0)
  check("the slider stops at the decision lap until Reveal", pw$lap_max() == b$ref_lap && !pw$step(1))
  pw$reveal(); session$flushReact()
  check("Reveal opens the replay laps but shows the result only at the last lap",
        pw$revealed() && pw$lap_max() == b$comparison_lap + 3 && !grepl("What happened", html_of(output$pw_call)))
  pw$stop_play(); pw$set_lap(pw$lap_max()); session$flushReact()
  check("at the last replay lap the battle's own result is shown", grepl("What happened", html_of(output$pw_call)) &&
          grepl("The model said <b>82%</b>", html_of(output$pw_call), fixed = TRUE))
  pw$choose(app$PW$battles$battle_id[1]); session$flushReact()
  check("choosing another battle hides the result again", !pw$revealed() && !grepl("What happened", html_of(output$pw_call)))

  session$setInputs(acc_outcome = "success_h3", acc_season = "test", gap = 1, response = "1",
                    model = "final_v1", outcome = "success_common_h3")
  t25 <- html_of(output$acc_test); t26 <- html_of(output$acc_transfer)
  check("2025 tile shows the saved predicted and observed rates",
        grepl("23.4%", t25, fixed = TRUE) && grepl("16.7%", t25, fixed = TRUE) && grepl("114 pairs", t25, fixed = TRUE))
  x <- fin("success_h3", "transfer")
  check("2026 tile shows the saved rates", grepl(app$pct1(x$mean_prediction), t26, fixed = TRUE) &&
        grepl(app$pct1(x$observed_rate), t26, fixed = TRUE))
  cmp <- html_of(output$acc_compare); b <- scores[model_id == "baseline_gap_v1" & outcome == "success_h3" & split == "test"]
  check("comparison shows the saved log loss for both models and says it is within noise",
        grepl(sprintf("%.3f", fin("success_h3", "test")$log_loss), cmp) && grepl(sprintf("%.3f", b$log_loss), cmp) &&
          grepl("within noise", cmp))
  check("calibration chart and timeline render", length(output$acc_calibration) > 0 && grepl("Frozen", html_of(output$acc_timeline)))
  session$setInputs(acc_outcome = "success_common_h3", acc_season = "transfer")
  y <- fin("success_common_h3", "test")
  check("switching outcome switches every tile to the saved common-lap scores",
        grepl(app$pct1(y$mean_prediction), html_of(output$acc_test), fixed = TRUE) &&
          grepl("2026, same", html_of(output$acc_compare)))
  check("calibration groups come from the saved file", nrow(app$ACC$calibration[model_id == "final_v1" & outcome == "success_common_h3" & split == "transfer"]) > 0 &&
          length(output$acc_bins) > 0)
})

cat(sprintf("ALL %d DASHBOARD CHECKS PASSED\n", ok))
