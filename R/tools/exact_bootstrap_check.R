# exact_bootstrap_check.R: run the R bootstrap on the Python run's own race draws.
#
#     python R/tools/python_draws.py        # writes R/output/python_draws/
#     Rscript R/tools/exact_bootstrap_check.R
#
# With the same draws, the R intervals should equal the committed Python ones in
# evaluation/training_runs/. Draws that the Python run could not fit (listed in its
# fitting_failures.csv) are left out here too. Writes to R/output/checks/exact_bootstrap/
# and prints the comparison. A verification aid only: run_all.R uses R's own draws.

if (!exists("ROOT")) source(Find(file.exists, file.path(c(".", "..", "../.."), "R", "setup.R")))
source(file.path(ROOT, "R", "05_bootstrap.R"))
source(file.path(ROOT, "R", "compare.R"))

pairs <- read_pairs()
for (oc in c("common_h3", "h3")) {
  py <- file.path(ROOT, "evaluation", "training_runs", oc)
  failed <- fread(file.path(py, "fitting_failures.csv"))
  out <- file.path(R_OUT, "checks", "exact_bootstrap", oc)
  bootstrap_window(pairs, paste0("success_", oc), draws_file = file.path(R_OUT, "python_draws", paste0("draws_", oc, ".csv")),
                   drop_draws = if (nrow(failed)) failed$draw else integer(0), out_dir = out)
  compare_tables(file.path(out, "window_grid.csv"), file.path(py, "window_grid.csv"),
                 c("model_id", "delay_group", "gap_sec"), c("p_success", "p_lo", "p_hi"), tol = 2e-6)
  compare_tables(file.path(out, "crossing_intervals.csv"), file.path(py, "crossing_intervals.csv"),
                 c("model_id", "delay_group", "threshold"), tol = 1e-6)
  compare_tables(file.path(out, "out_of_bag_intervals.csv"), file.path(py, "out_of_bag_intervals.csv"),
                 c("model_id", "metric"), tol = 1e-6)
}
