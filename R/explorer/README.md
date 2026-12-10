# Undercut explorer (R Shiny)

An interactive app for playing with the model's chance that an undercut sticks. Set
your gap to the rival when you pit, when the rival responds (1, 2 or 3 laps later)
and the race situation, and the app shows:

* the chance the undercut sticks (you stay ahead for three laps), with a likely range;
* the curve over supported gaps for both responses in the common-lap view, with the plain pair dashed for
  comparison once you move a slider;
* the gaps where the chance falls below 50% and 25% for the situation you set;
* which inputs move the chance most from where you are (each from its 10th to its
  90th training percentile);
* how often it actually happened in the 2018 to 2023 races at a similar gap.

## Run it

From the repository root:

```sh
Rscript -e "shiny::runApp('R/explorer', launch.browser = TRUE)"
Rscript R/explorer/test_explorer.R
Rscript R/explorer/test_explorer.R --write-verification
```

Install `shiny`, `ggplot2` and `data.table`. The app uses the committed analysis
outputs and runs without raw race files.

## Model Validation

Use the **Model Validation** tab to review the training and evaluation timeline,
inspect calibration bins, compare predicted and observed success by season, compare
the baseline and final scores and their paired race-bootstrap intervals, and see
which calculation checks ran. The two evaluation years use the frozen 2018–2024
fit. The prediction tab uses the existing 2018–2023 explorer fit.

The tab reads aggregate evidence from `R/output/locked/heldout_scores.csv`,
`evaluation/locked_results/{test,transfer}/{calibration,metric_intervals}.csv`,
and the coverage, fit, tuning and cross-validation summaries under `R/output/`.
The 2024 tuning counts are for own-lap success, the outcome used for selection.
Calibration bins and season-average rates have counts in place of uncertainty
intervals. The saved paired Brier and log-loss intervals resample whole races with
the models held fixed. Cross-validation used precomputed circuit inputs, and four
eligible 2026 Sepang pairs use same-race pit-lane information (validity audit #70).

The test command runs 48 prediction and validation checks. With
`--write-verification` it also updates `R/explorer/verification.csv`, which contains
the actual outcomes and an input fingerprint. The app flags missing or stale
receipts. The tests use the saved evaluation summaries and reference crossings.

To test the standalone class submission, run the same command from the source
root with `--standalone=/path/to/01_Submission_Code --write-verification`. With
spaces in the path, quote the entire standalone argument. The standalone app
uses the same validation module, bundled aggregate CSVs, and its own receipt.

## How it relates to the other app

`demo/app.R` is the report's app: it draws the fixed window from the 1,000-draw
bootstrap grid (`R/output/app/window_grid.csv`) and never fits a model. This app
answers "what if": at start-up it refits the gap-only, primary and final models on the
2018 to 2023 training pairs with the code in `R/03_model.R` (about two seconds), then
predicts for whatever the sliders say. With every input at the plain pair, its curves
equal `R/output/app/window_grid.csv` to the sixth decimal and its 50% and 25% points
are the report's (0.85 and 1.87 s for a 1-lap response, 1.28 and 2.63 s for 2 to 3
laps); `test_explorer.R` checks this.

## What to keep in mind

* The model pools a 2-lap and a 3-lap response into one group, so those two give the
  same answer.
* The likely range comes from the fit's standard errors (delta method on the linear
  predictor, race SD held at its estimate). It is usually a little narrower than the
  report's bootstrap range, which the app also shows when the inputs are the plain pair
  at a 0.1 s gap.
* Gaps outside those seen in training for the chosen response, and inputs outside the
  middle 90% of training pairs, are flagged as extrapolation.
* No 2024, 2025 or 2026 outcome is read: `read_pairs()` blanks them as it reads the
  file, and only training rows are fitted.

The primary outcome shows only the selected response because its comparison lap
differs between delays. Changing outcome resets the feature defaults to that
outcome's plain profile. Nearby historical rates include completed, missing and
total pairs and contributing races. Multiple threshold crossings are labelled
ambiguous. Inputs are never silently clipped. The approximate 95% fit interval
holds the race SD fixed; it is not a prediction interval or simultaneous band.

This is an educational and retrospective tool. Circuit inputs are retrospective
training summaries; the archived unseen-circuit fallback is not valid for live use
(D-019). On this Windows installation all 28 assertions pass but the process exits
abnormally after loading Shiny. A clean process exit on the intended machine and
observed user trials remain necessary.
