# Undercut explorer (R Shiny)

> **Now the What-if tab of the dashboard** (`R/dashboard`, issue #79). `app.R` here only
> starts the dashboard; `model.R` and `test_explorer.R` stay here. The interface notes
> below describe the old single-page layout; see `R/dashboard/README.md` for the new one.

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
Rscript R/explorer/test_explorer.R      # 34 checks
```

Packages: `shiny`, `ggplot2`, `data.table`. It needs only the committed
`R/output/derived/pairs.csv`; no raw data.

## Guards from the model checks (issue #76)

Train-only checks (`analysis/sensitivity/model_checks.py`) found where the final model
stops being trustworthy. The app now:

* has no cars-between control (D-023). `final_v1` still uses cars between, and the app
  holds it at none, the plain pair's value, as the report's window does. Its
  straight-line term gave 93% with nine cars at a 1 s gap, and in past races it shows
  only as a step at two cars, mostly at gaps of 4 to 6 s;
* groups the inputs: recent pace is "backed by past races"; tyre-age difference,
  rejoin traffic, pit-lane time, passing rate and track temperature are marked
  **weak evidence** (their 95% intervals cross zero), here and in the swing chart;
* shows a red note and fades the big number when the whole combination of settings is
  further from the nearest training pair (gap and the model's inputs, each in training
  SDs) than 99% of training pairs are from theirs, even if each slider is in range.

With every input at the plain pair nothing changes: same curves, same 50% and 25%
points as the report.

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
(D-021). All 36 assertions pass. On one Windows installation the process then exits
abnormally after loading Shiny; on Linux (R 4.3) it exits cleanly. A clean process exit on the intended machine and
observed user trials remain necessary.
