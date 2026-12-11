# The analysis in R

This folder reproduces the whole undercut-window analysis in R (DSC 355 requires R).
The analysis was first built in Python (`pipeline/`, `models/`, `evaluation/`,
`analysis/`, `figures/`). Each R file below is a translation of the Python file named
in its header, not a redesign: same definitions, same models, same rules. DECISIONS
D-017 records why, and how the held-out seasons are protected.

## Run it

```
Rscript R/run_all.R <path to F1_Pit_Wall_2018_2026>     # everything, about 40 minutes on three cores
Rscript R/verify.R                                       # every R table against the Python one
```

The raw snapshot is never committed; pass its folder. Packages: `data.table`,
`ggplot2`, `patchwork`, `lme4`, `jsonlite`, `digest`, and `rmarkdown` for the report
document. `R_CORES` sets how many processes the bootstraps use (default: all cores but
one). Results never depend on it, because every random draw is made before any fit.

`undercut_window_analysis.Rmd` walks through the analysis in one document that runs top
to bottom in a fresh R session in under a minute: it refits the models and redraws the
figures live, and reads the 1,000-draw bootstrap results from `R/output/` (set
`params$rerun = TRUE` and give `params$raw` to rebuild everything). The knitted copy is
`undercut_window_analysis.html`.

## Files, in run order

| File | What it does | Python original |
|---|---|---|
| `setup.R` | Paths, constants, `read_pairs()` (the holdout-safe loader), helpers | |
| `01_pairs.R` | Pit-cycle pairs and no-response records from the raw laps; core-scope counts | `pipeline/build_pairs.py`, `analysis/coverage/` (core scope only) |
| `02_features.R` | Decision-time features and the two 2024 candidate terms | `pipeline/features.py`, `pipeline/candidates.py` |
| `03_model.R` | Spline design, the random-intercept logistic likelihood (25-node Gauss-Hermite), fitting and prediction | `models/core.py` |
| `04_window.R` | Fits, the training window and its crossings, the `lme4::glmer` cross-check | `models/build_outputs.py`, `evaluation/evaluate.py` |
| `05_bootstrap.R` | Whole-race bootstrap of the window and out-of-bag scores; the window grid the Shiny app in `demo/` reads (`output/app/`) | `evaluation/bootstrap.py` |
| `06_sensitivity.R` | Averaged window, horizons, season cross-validation, condition shifts, feature support | `analysis/sensitivity/window_checks.py` |
| `07_extensions.R` | Observed rates by gap, extensions 1 to 4 | `figures/stats.py`, `figures/plot_windows.py`, `analysis/extensions/*` |
| `13_car_driver.R` | Extension 8: car and driver strength from earlier races, season cross-validation, window shift, observed rates (run by step 6b of `run_all.R`) | `analysis/extensions/car_driver/` |
| `08_raw_checks.R` | Exclusion reasons, missing outcomes, traffic proxy, no-response rate | `analysis/sensitivity/raw_checks.py` |
| `09_tune_freeze.R` | The 2024 selection rule and the 2018-2024 refit | `models/tune.py`, `models/freeze.py` |
| `10_locked.R` | Hash check of the saved 2025 and 2026 results; frozen-prediction check | (reads `evaluation/locked_results/`) |
| `11_simulate.R` | Monte Carlo pit cycles and the replay data | `models/simulate.py`, `models/simulation_figures.py` |
| `12_figures.R` | Every report figure in ggplot2 | `report/figures/make_report_figures.py` and the plots above |
| `compare.R`, `verify.R` | Cell-by-cell comparison with the Python tables | |
| `explorer/` | Interactive Shiny app: move the gap, the rival's response and the race situation and see the chance the undercut sticks (refits on the training races at start-up) | |
| `dashboard/` | The Shiny dashboard: Pit Wall, What-if and Accuracy tabs in one app (issues #79, #82) | |
| `pitwall/` | Data for the dashboard's Pit Wall tab: `build_data.R` replays the 2025 pit battles lap by lap with the frozen model and writes CSV files to `pitwall/data/` (issues #68, #82) | |
| `tools/` | `python_draws.py` and `exact_bootstrap_check.R`: the bootstrap on Python's own draws | |

## Held-out seasons

* `read_pairs()` blanks every outcome column of 2025 and 2026 rows as it reads the
  file, and of 2024 rows unless `keep_tune = TRUE`. Only `09_tune_freeze.R` asks for
  2024 outcomes (issue #61 is labelled holdout), to repeat the selection and the
  2018-2024 refit that were already run.
* Nothing in R scores 2025 or 2026. The locked runs happened once, on 27 November 2026.
  `10_locked.R` checks that the 20 files their receipts recorded are unchanged, and that
  the R refit predicts every 2025 and 2026 core pair as the frozen Python file does
  (to the sixth decimal), so the saved scores are the R model's scores too.
* `08_raw_checks.R` counts missing three-lap outcomes for the training seasons only,
  because the loader also blanks the follow-up status of 2024-2026 rows.

## How closely R matches Python

`R/output/checks/comparison.csv` lists every check. In short:

* **Identical:** pairs, features, no-response records, coefficients, fit summaries,
  predictions, windows and crossings, every sensitivity check, observed rates,
  extensions 1 to 4, the raw-data checks, the 2024 scores and selection, and the
  2018-2024 frozen predictions (to the sixth decimal both sides round to: 2 of 3,688
  differ by one unit in that digit).
* **One exception:** four pairs' pit-lane excess (an extension column) differs by
  0.001 s, because pandas' default fast float parser reads four raw pit-lane times one
  unit in the last place off; with `float_precision="round_trip"` pandas agrees with R.
  No model or result uses that column at those rows' precision.
* **Random draws:** bootstrap ranges and Monte Carlo rates use R's random numbers, so
  they agree with the Python ones only up to resampling noise. Given the Python run's
  own race draws (`tools/exact_bootstrap_check.R`), the R bootstrap reproduces the
  Python ranges exactly. The one draw the Python fit could not finish (common-lap
  outcome, draw 861) is fitted without trouble in R, so the exact check leaves it out.
* **lme4:** the final model refitted with `lme4::glmer` (adaptive quadrature, 25 nodes)
  agrees with the hand-written likelihood to within 1e-4 in every coefficient and the
  race SD.
