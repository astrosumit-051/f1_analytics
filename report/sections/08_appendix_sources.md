```{=openxml}
<w:p><w:r><w:br w:type="page"/></w:r></w:p>
```

# Appendix B: Sources and reproducibility {-}

Every number in this report comes from a file committed to the project repository.
In Appendix A the footnotes name the file. For sections 1 to 6, the table below does.
The rest of this appendix says how those files are made and how to check them.

| Where in the report | What | File |
| ---------------------- | ---------------------------------------- | ---------------------------------------- |
| Section 1 | Proposal and analysis decisions | `Proposal/F1_Undercut_Window_Proposal_v2.docx` (revision 3) and `DECISIONS.md` (D-001 to D-019) |
| Section 2 | Core pairs by season (922 pairs, 151 races) | `analysis/coverage/output/core_scope_races_by_split.csv`; every exclusion in Appendix A.1 |
| Section 2 | Training success rate (108 of 473) | `evaluation/TRAINING_INTEGRATION.json` and `models/output/fit_summary.csv` |
| Section 2 | Replay of the 2021 United States Grand Prix | `R/11_simulate.R` and `R/12_figures.R` (recorded lap times) |
| Sections 2, 3, 5 | Rival did not answer within three laps (56%) | `analysis/sensitivity/output/no_response_rate.csv`, training seasons only (decision D-016) |
| Section 3 | Missing outcomes (22.8% against 21.9%) | `analysis/sensitivity/output/train_missing_outcomes.csv` |
| Section 4.1 | Window table and crossings, plain pair | `R/output/training_runs/common_h3/window_point.csv`, `window_grid.csv` and `crossing_intervals.csv` |
| Section 4.1 | Window averaged over real pairs | `R/output/sensitivity/averaged_crossings.csv` |
| Section 4.2 | Where the window closes as the situation changes | `analysis/sensitivity/output/condition_shifts.csv`, common lap, training seasons |
| Section 4.2 | Slow stop | `analysis/extensions/execution/output/tolerance.csv` and `observed_by_excess.csv` (extension 1) |
| Section 4.2 | The view from the car ahead | `analysis/extensions/defender/results/train/defender_rates.csv` and `matched_overlap.csv` (extension 2) |
| Section 4.2 | Tyre choice at the stop | `analysis/extensions/tyre_choice/output/coefficients.csv` (extension 3) |
| Section 4.2 | Car and driver strength | `R/output/extensions/car_driver/` (`context.csv`, `crossings.csv`, `observed_by_band.csv`, `cv_scores.csv`; extension 8) |
| Section 4.3 | Raw rates by gap | `figures/training/observed_by_gap.csv`, descriptive |
| Section 4.3 | Three-lap horizon | `analysis/sensitivity/output/horizon_rates.csv` and `horizon_crossings.csv` |
| Section 4.3 | Simulator check on the training seasons | `R/output/simulation/season_check.csv` |
| Section 4.4 | 2024 selection scores | `models/output/tuning/tune_metrics.csv` |
| Section 4.4 | 2025 locked test | `evaluation/locked_results/test/` (receipt `evaluation/locked_receipts/test.json`) |
| Section 4.4 | 2026 description | `evaluation/locked_results/transfer/` (receipt `evaluation/locked_receipts/transfer.json`) |
| Section 4.4 | Expected gain from leaving out one season at a time (0.025) | `R/output/sensitivity/season_cv.csv` |
| Section 4.5 | Pit-wall guide, frozen window | `evaluation/locked_results/test/crossings.csv`; ranges in `data/derived/frozen/crossing_intervals.csv` |
| Section 4.6 | Simulation | `R/11_simulate.R`; `R/output/simulation/scenario_grid.csv` |
| Section 5 | Deleted laps, missing outcomes, extreme predictions | `analysis/sensitivity/output/exclusion_reasons_by_split.csv`, `missing_h3_by_split.csv`, `feature_support.csv` and `extreme_predictions.csv` |
| Section 6 | Rules for AI sessions | `CLAUDE.md` and `CONTRIBUTING.md` |
| Section 6 | Commit and pull request counts | `git log` on the main branch |
| Section 6 | Early look at 2025 by a prototype | Decision D-011 |
| Section 6 | Scope decisions of November 19, 2026 | `README.md` |

Table: The file behind each number in the main text.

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
4. *Report:* `sh report/build.sh` writes `report/build/undercut_window_report.docx`.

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
