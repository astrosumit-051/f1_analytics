# app.R: the undercut explorer is now the What-if tab of the dashboard (issue #79).
# This file keeps the old command working; it starts the whole dashboard.
#
#   Rscript -e "shiny::runApp('R/explorer', launch.browser = TRUE)"   # same as R/dashboard

source(Find(file.exists, file.path(c(".", "..", "../.."), "R", "dashboard", "app.R")), local = TRUE)$value
