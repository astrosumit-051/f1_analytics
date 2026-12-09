```{=openxml}
<w:p><w:r><w:br w:type="page"/></w:r></w:p>
```

# Appendix B: Sources and reproducibility {-}

Every number in this report comes from a file committed to the project repository,
and the footnotes name it. This appendix says how those files are made and how to
check them.

**Raw data.** The raw F1 Pit Wall snapshot (November 12, 2026 export) is not in the
repository and must never be committed. Its SHA-256 hashes are, so a local copy can be
checked before anything is rebuilt.^[`data/raw_snapshot.sha256`. Check a local copy
with `grep -v '^#' data/raw_snapshot.sha256 | sha256sum -c` from inside the snapshot
folder.] Every script that needs the raw files takes their path as an argument.

**Rebuilding the analysis in R.** The analysis is written in R in `R/`, as the
course requires. From the repository root:

1. *Everything from the raw data:* `Rscript R/run_all.R <raw folder>` rebuilds every
   table and figure in run order: pairs and features, the model fits and the `lme4`
   cross-check, the bootstrap ranges, the sensitivity checks, the extensions, the
   raw-data checks, the simulation, the 2024 selection and the 2018 to 2024 refit, the
   checks of the locked results, and the figures. It takes about an hour on four cores
   and writes `R/output/`.
2. *The walkthrough:* `R/undercut_window_analysis.Rmd` runs top to bottom in a fresh R
   session in under a minute. It refits the models, recomputes every point estimate
   and redraws the figures, and reads the 1,000-draw bootstrap results from
   `R/output/`. The knitted copy is `R/undercut_window_analysis.html`.
3. *The check against Python:* `Rscript R/verify.R` compares every R table with the
   Python one, cell by cell, and writes `R/output/checks/comparison.csv`.
4. *Report:* `python report/build.py` writes `report/build/undercut_window_report.docx`
   and normalises Word's table grids. It uses the same pandoc source and reference
   styles as `sh report/build.sh` and locates RStudio's pandoc on Windows.

**How the R and Python versions agree.** The analysis was first built in Python, and
each R file translates one Python file with the same definitions, models and rules
(decision D-017). Every deterministic number agrees: the pairs and features, the
coefficients, the window and its crossings, the sensitivity checks, the extensions,
the 2024 scores and the frozen predictions. The one exception is four pit-lane times
0.001 s apart, caused by the Python CSV reader, in a column no result uses at that
precision. Bootstrap ranges and simulation counts depend on random draws, so R's
differ from Python's by resampling noise; given the Python run's own race draws, R
reproduces the Python ranges exactly.^[`R/tools/exact_bootstrap_check.R`.] The ranges,
simulation counts and figures in this report come from the R runs. Footnotes that
name a Python file point to a deterministic result that R reproduces cell for cell.

**The Python reference.** Run from the repository root, in this order. Each folder's
README gives the options.

1. *Pairs and features:* `python pipeline/build_pairs.py <raw folder>` writes
   `data/derived/pairs.csv` and `no_response.csv`, with the feature columns still
   blank; `python pipeline/features.py <raw folder>` fills the decision-time features;
   `python pipeline/candidates.py <raw folder> --write-pairs` adds the two terms chosen
   on 2024 (recent pace and track temperature); then
   `python contracts/check_contract.py pairs data/derived/pairs.csv` checks the table.
2. *Training fits:* `python models/build_outputs.py` writes `models/output/`,
   `data/derived/predictions.csv` and `window_grid.csv`.
3. *Bootstrap intervals:* `python evaluation/bootstrap.py`, with the options in
   `evaluation/training_runs/README.md`, writes `evaluation/training_runs/`.
4. *Sensitivity checks:* `python analysis/sensitivity/window_checks.py` and
   `python analysis/sensitivity/raw_checks.py <raw folder>` write
   `analysis/sensitivity/output/`.
5. *Figures:* `python figures/plot_windows.py` (options in `figures/README.md`) writes
   `figures/training/`; `python report/figures/make_report_figures.py` writes
   `report/figures/`.
6. *Simulation:* `python models/simulate.py`, then
   `python models/simulation_figures.py <raw folder>`, write
   `models/output/simulation/`.

The 2025 locked test and the 2026 check are deliberately in neither list. They were
each run once in Python, under the issue authorized for them, and must not be run
again. Their results are committed under `evaluation/locked_results/`, and the figures
read those files without opening any outcome. R does not score them: its loader drops
the 2025 and 2026 outcomes as it reads the data. It checks instead that the saved
results are unchanged since the run and that its own 2018 to 2024 refit predicts every
held-out pair as the frozen file does.^[`R/10_locked.R`; results in
`R/output/locked/`.] The 2024 selection was also run once in Python; R repeats it,
under an issue authorized to read 2024 outcomes (#61), and reaches the same scores and
the same choice.

**Held-out governance.** The season split was fixed before any model was fitted
(D-003). The model, its inputs and the test code were frozen and pinned by hash
before the 2025 run (D-012, signed off as recorded in D-013), and the 2026 check was
authorized separately (D-014). Each run left a receipt with the hashes of its inputs
and outputs.^[`evaluation/locked_receipts/test.json` and `transfer.json`;
authorizations in `evaluation/locked_authorization.json` and
`transfer_authorization.json`.]

**Checks that anyone can rerun.** The automated tests cover the models, the simulator,
the evaluation code, the locked-run safeguards, the figures, two extensions and the
sensitivity checks: `python -m pytest -q`
passed 64 tests and skipped 1 on November 29. A rebuild from the raw snapshot on
November 28 reproduced `pairs.csv`, `no_response.csv` and `tuning_candidates.csv`
byte for byte.

The December 9 audit adds `python evaluation/audit_validity.py <raw folder>`:
6,768 independent training arithmetic checks, no discrepancy. Its JSON includes
SHA-256 fingerprints for 21 unchanged archived files. `python -m pytest -q` now
passes 67 tests. `Rscript R/test_validity.R` passes five sentinel and comparison
checks, and `Rscript R/verify.R` passes 69 table comparisons with the four documented
0.001-second extension-column differences identified separately. The explorer
passes all 28 assertions; the desktop app and newly rebuilt bundle also reach all
assertions. However, their processes crash during shutdown on this Windows R
installation: a minimal `library(shiny)` script reproduces it while base R exits
normally. This remains a runtime failure, not a clean process pass. Commands, return
codes and logs are in `evaluation/audit_checks_2026_12_09.json`. These checks do not
rerun the locked evaluation or establish observed user performance.

**Interactive view.** The interactive view is an R Shiny app in `demo/`. Run it with
`Rscript -e "shiny::runApp('demo', launch.browser=TRUE)"` and test it with
`Rscript --vanilla demo/test_app.R`. It reads only the R outputs (the pairs, the
no-response records and the training window with its bootstrap ranges) and fits
nothing at start-up.

**Software.** The R code needs R 4.3 or later with `data.table`, `ggplot2`, `patchwork`,
`lme4`, `jsonlite`, `digest` and `rmarkdown` (`R/README.md`); the session details are at
the end of the knitted walkthrough. Python packages and versions are listed in
`requirements.txt`. The
report is built with pandoc from `report/sections/`, using the Word styles in
`report/reference.docx`.
