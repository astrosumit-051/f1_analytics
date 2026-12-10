# test_dashboard.R: checks for the dashboard's Pit Wall and Accuracy tabs (issue #79).
# The What-if tab is checked by R/explorer/test_explorer.R; the Pit Wall page itself by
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

# 2. The Pit Wall tab shows the class page itself, so the two cannot drift apart.
check("Pit Wall tab embeds the offline class page",
      grepl('src="pitwall/pit_wall_assistant.html?embed=1"', ui, fixed = TRUE) &&
        file.exists(file.path(app$PITWALL_DIR, "pit_wall_assistant.html")))
page <- readChar(file.path(app$PITWALL_DIR, "pit_wall_assistant.html"), file.size(file.path(app$PITWALL_DIR, "pit_wall_assistant.html")), useBytes = TRUE)
check("Pit Wall shows a result only from showResult(), called only after Reveal",
      length(gregexpr("showResult()", page, fixed = TRUE)[[1]]) == 2 &&
        grepl("if (revealed && lap === b.laps[b.laps.length - 1].lap) showResult();", page, fixed = TRUE))
check("Pit Wall battle list is ordered by race and lap, not by result",
      !grepl("result.success", sub("(?s).*function battleLabel(.*?)function choose.*", "\\1", page, perl = TRUE), fixed = TRUE))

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
  check("calibration chart and timeline render", grepl("data-kind=\"bars\"", html_of(output$acc_calibration), fixed = TRUE) && grepl("Frozen", html_of(output$acc_timeline)))
  session$setInputs(acc_outcome = "success_common_h3", acc_season = "transfer")
  y <- fin("success_common_h3", "test")
  check("switching outcome switches every tile to the saved common-lap scores",
        grepl(app$pct1(y$mean_prediction), html_of(output$acc_test), fixed = TRUE) &&
          grepl("2026, same", html_of(output$acc_compare)))
  check("calibration groups come from the saved file", nrow(app$ACC$calibration[model_id == "final_v1" & outcome == "success_common_h3" & split == "transfer"]) > 0 &&
          length(output$acc_bins) > 0)
})

cat(sprintf("ALL %d DASHBOARD CHECKS PASSED\n", ok))
