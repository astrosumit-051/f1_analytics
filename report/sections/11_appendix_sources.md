```{=openxml}
<w:p><w:r><w:br w:type="page"/></w:r></w:p>
```

# Appendix: Sources and reproducibility {-}

Every number in this report comes from a file committed to the project repository
(github.com/astrosumit-051/f1_analytics). The raw snapshot is not in the repository;
its SHA-256 hashes are, in `data/raw_snapshot.sha256`, and every script takes the raw
folder as an argument. The snapshot was built with the Colab notebook
`F1_Pit_Wall_2018_2026_Colab.ipynb`, whose `run_metadata.json` records the source
(`archive`, tif1 0.11.3) and the 193 races loaded.

From the repository root:

1. `Rscript R/run_all.R <raw folder>` rebuilds every table and figure in `R/output/`
   (about an hour on four cores).
2. `R/undercut_window_analysis.Rmd` walks through the analysis and runs top to bottom
   in a fresh R session in under a minute.
3. `Rscript R/verify.R` compares every R table with the original Python one.
4. `Rscript -e "shiny::runApp('R/dashboard')"` opens the dashboard; the test scripts
   in `R/dashboard/`, `R/explorer/` and `R/pitwall/` check its three tabs.
5. `python evaluation/audit_validity.py <raw folder>` rechecks the training pairs
   against the raw laps; `Rscript R/test_validity.R` checks the holdout guard.
6. `sh report/build.sh` builds this report from `report/sections/`.

| Report part | Main source files (folders under the repository root) |
| ---------------------- | ---------------------------------------- |
| 2 Data, Tables 2 and 3 | `analysis/coverage/output/`, `analysis/sensitivity/output/` (`exclusion_reasons_by_split.csv`, `train_missing_outcomes.csv`, `missing_h3_by_split.csv`, `no_response_rate.csv`) |
| 3.2 Cars at the pit exit | `analysis/sensitivity/output/traffic_proxy.csv`; definitions in `contracts/schema.csv` |
| 4 Model, Tables 5 and 6 | `models/core.py`, `R/03_model.R`, `models/output/coefficients.csv`, `R/output/tuning/` (`models/output/tuning/` holds the Python copy) |
| 4.6 Locking the model | `DECISIONS.md` (D-010 to D-014), `data/derived/frozen/freeze.json` |
| 5.1 Window, Table 7 | `R/output/training_runs/common_h3/`, `R/output/sensitivity/averaged_crossings.csv` |
| 5.2 Table 8 | `analysis/sensitivity/output/condition_shifts.csv` |
| 5.3 Extra analyses | `analysis/extensions/`, `R/output/extensions/car_driver/`, `R/output/simulation/` |
| 6.1 to 6.3, Tables 9 and 10 | `figures/training/observed_by_gap.csv`, `analysis/sensitivity/output/` (`horizon_*`, `model_checks_*`, `season_cv.csv`) |
| 6.4 Table 11 | `evaluation/locked_results/test/` and `transfer/`, `evaluation/locked_receipts/` |
| 6.5 Checks | `evaluation/audit_2026_12_09.json`, `R/README.md`, `R/output/simulation/season_check.csv` |
| 7 Dashboard | `R/dashboard/`, `evaluation/locked_results/test/crossings.csv`, `R/output/simulation/` |
| Figures 1, 3, 4, 7 | `R/output/figures/`; Figure 2 is the left panel of `undercut_window.png`; Figures 5 and 6 are dashboard screenshots |

Table: Table A1. Where the numbers come from.

The analysis was first built in Python and then translated to R, which gives the same
result for every number that does not involve random draws (decision D-017). The 95% ranges, simulation counts and figures
come from the R runs. The 2025 and 2026 seasons were each scored once, and the R code
only checks the saved results.
