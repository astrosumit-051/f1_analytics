# The analysis in R

This folder reproduces the whole undercut-window analysis in R (DSC 355 requires R).
The analysis was first built in Python (`pipeline/`, `models/`, `evaluation/`,
`analysis/`, `figures/`). Each step of `analysis.R` is a translation of the Python file
named in its header, not a redesign: same definitions, same models, same rules. DECISIONS
D-017 records why, and how the held-out seasons are protected.

## Run it

All the R code is in five files (issue #85):

| File | What it holds |
|---|---|
| `analysis.R` | The whole analysis, from the raw laps to every result, figure and the Pit Wall data |
| `tests.R` | Every check: the audit checks, the Pit Wall data, the What-if model, the dashboard, the comparison with Python |
| `dashboard/app.R` | The Shiny dashboard: its data, the What-if model and the three tabs (Pit Wall, What-if, Accuracy) |
| `dashboard/visuals.R` | Every chart and card of the dashboard, and its look |
| `undercut_window_analysis.Rmd` | The analysis walked through in one document (knitted: `undercut_window_analysis.html`) |

```
Rscript R/analysis.R <path to F1_Pit_Wall_2018_2026>   # everything, about 40 minutes on three cores
Rscript R/tests.R                                      # the fast checks (committed files only)
Rscript R/tests.R verify                               # every R table against the Python one
Rscript -e "shiny::runApp('R/dashboard')"              # the dashboard (or open app.R in RStudio, Run App)
```

The raw snapshot is never committed; pass its folder. The run reads
`all_laps_enriched.csv`, `all_pit_stops.csv` and `completed_race_catalog.csv` from it, and
`sessions/<race>/results.csv` for the 2018 to 2023 races (step 6b). Packages: `data.table`,
`ggplot2`, `patchwork`, `lme4`, `jsonlite`, `digest`, `shiny`, `bslib`, and `rmarkdown`
for the report document. `R_CORES` sets how many processes the bootstraps use (default:
all cores but one). Results never depend on it, because every random draw is made before
any fit. The last step of `analysis.R` runs the same comparison as `Rscript R/tests.R verify`.

`undercut_window_analysis.Rmd` walks through the analysis in one document that runs top
to bottom in a fresh R session in under a minute: it refits the models and redraws the
figures live, and reads the 1,000-draw bootstrap results from `R/output/` (set
`params$rerun = TRUE` and give `params$raw` to rebuild everything). The knitted copy is
`undercut_window_analysis.html`.

Other folders: `output/` holds every R result; `pitwall/data/` the Pit Wall's CSV files
(written by step 12 of `analysis.R`); `tools/python_draws.py` writes the Python run's
bootstrap draws for `Rscript R/tests.R exact-bootstrap`.

## The steps of analysis.R, in run order

Until #85 each step was its own file; `analysis.R` holds them as sections, in this
order, with the code unchanged. Sourcing `analysis.R` only defines the functions; the
run starts only under `Rscript`.

| Step | What it does | Was | Python original |
|---|---|---|---|
| Setup | Paths, constants, `read_pairs()` (the holdout-safe loader), helpers | `setup.R` | |
| 1 | Pit-cycle pairs and no-response records from the raw laps; core-scope counts | `01_pairs.R` | `pipeline/build_pairs.py`, `analysis/coverage/` (core scope only) |
| 2 | Decision-time features and the two 2024 candidate terms | `02_features.R` | `pipeline/features.py`, `pipeline/candidates.py` |
| 3 | Spline design, the random-intercept logistic likelihood (25-node Gauss-Hermite), fitting and prediction; fits, the training window and its crossings, the `lme4::glmer` cross-check | `03_model.R`, `04_window.R` | `models/core.py`, `models/build_outputs.py`, `evaluation/evaluate.py` |
| 4 | Whole-race bootstrap of the window and out-of-bag scores; the window grid the Shiny app in `demo/` reads (`output/app/`) | `05_bootstrap.R` | `evaluation/bootstrap.py` |
| 5 | Averaged window, horizons, season cross-validation, condition shifts, feature support | `06_sensitivity.R` | `analysis/sensitivity/window_checks.py` |
| 6 | Observed rates by gap, extensions 1 to 4 | `07_extensions.R` | `figures/stats.py`, `figures/plot_windows.py`, `analysis/extensions/*` |
| 6b | Extension 8: car and driver strength from earlier races, season cross-validation, window shift, observed rates | `13_car_driver.R` | `analysis/extensions/car_driver/` |
| 7 | Exclusion reasons, missing outcomes, traffic proxy, no-response rate | `08_raw_checks.R` | `analysis/sensitivity/raw_checks.py` |
| 8 | Monte Carlo pit cycles and the replay data | `11_simulate.R` | `models/simulate.py`, `models/simulation_figures.py` |
| 9 | The 2024 selection rule and the 2018-2024 refit | `09_tune_freeze.R` | `models/tune.py`, `models/freeze.py` |
| 10 | Hash check of the saved 2025 and 2026 results; frozen-prediction check | `10_locked.R` | (reads `evaluation/locked_results/`) |
| 11 | Every report figure in ggplot2 | `12_figures.R` | `report/figures/make_report_figures.py` and the plots above |
| 12 | The Pit Wall data: the 2025 pit battles lap by lap with the frozen model, as CSV files in `pitwall/data/` | `pitwall/build_data.R`, `pitwall/pitwall_data.R` | |
| 13 | Every R table against the committed Python one (from `tests.R`) | `verify.R`, `compare.R` | |

## Held-out seasons

* `read_pairs()` blanks every outcome column of 2025 and 2026 rows as it reads the
  file, and of 2024 rows unless `keep_tune = TRUE`. Only step 9 asks for
  2024 outcomes (issue #61 is labelled holdout), to repeat the selection and the
  2018-2024 refit that were already run.
* Nothing in R scores 2025 or 2026. The locked runs happened once, on 27 November 2026.
  Step 10 checks that the 20 files their receipts recorded are unchanged, and that
  the R refit predicts every 2025 and 2026 core pair as the frozen Python file does
  (to the sixth decimal), so the saved scores are the R model's scores too.
* Step 7 counts missing three-lap outcomes for the training seasons only,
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
  own race draws (`Rscript R/tests.R exact-bootstrap`), the R bootstrap reproduces the
  Python ranges exactly. The one draw the Python fit could not finish (common-lap
  outcome, draw 861) is fitted without trouble in R, so the exact check leaves it out.
* **lme4:** the final model refitted with `lme4::glmer` (adaptive quadrature, 25 nodes)
  agrees with the hand-written likelihood to within 1e-4 in every coefficient and the
  race SD.
