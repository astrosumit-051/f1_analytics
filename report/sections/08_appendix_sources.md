# Appendix B: Sources and reproducibility {-}

Every number in this report comes from a file committed to the project repository.
Appendix A's footnotes name the file for each technical result. The raw F1 Pit Wall
snapshot is not in the repository; its SHA-256 hashes are, in
`data/raw_snapshot.sha256`, and every script takes the raw folder as an argument.

From the repository root:

1. `Rscript R/run_all.R <raw folder>` rebuilds every table and figure in `R/output/`
   (about an hour on four cores).
2. `R/undercut_window_analysis.Rmd` walks through the analysis and runs top to bottom
   in a fresh R session in under a minute.
3. `Rscript R/verify.R` compares every R table with the original Python one.
4. `sh report/build.sh` builds this report from `report/sections/`.
5. `python evaluation/audit_validity.py <raw folder>` rechecks the training pairs
   against the raw laps, and `Rscript R/test_validity.R` checks the holdout guard.

| Report section | Main source files |
| ---------------------- | ---------------------------------------- |
| 2 Data | `analysis/coverage/output/core_scope_races_by_split.csv`, `analysis/sensitivity/output/no_response_rate.csv` |
| 4.1 Window | `R/output/training_runs/common_h3/`, `R/output/sensitivity/averaged_crossings.csv` |
| 4.2 What moves it | `analysis/sensitivity/output/condition_shifts.csv`, `analysis/extensions/`, `R/output/extensions/car_driver/` |
| 4.3 Which inputs hold up | `analysis/sensitivity/output/model_checks_*.csv`, `model_checks.json` |
| 4.4 Checks | `figures/training/observed_by_gap.csv`, `analysis/sensitivity/output/horizon_rates.csv` |
| 4.5 New seasons | `evaluation/locked_results/test/` and `transfer/`, with receipts in `evaluation/locked_receipts/` |
| 4.6 Pit-wall guide | `evaluation/locked_results/test/crossings.csv` |
| 4.7 Simulation | `R/11_simulate.R`, `R/output/simulation/` |
| 6 AI use | `CLAUDE.md`, `CONTRIBUTING.md`, `DECISIONS.md` and the git history |

Table: Where the main-text numbers come from.

The analysis was first built in Python and then translated to R, which reproduces every
deterministic number (decision D-017). Bootstrap ranges, simulation counts and figures
come from the R runs. The 2025 and 2026 seasons were each scored once, and the R code
only checks the saved results.
