# Undercut dashboard (R Shiny)

One app, three tabs, built on the frozen model `final_v1` (issue #79). It replaces the
separate explorer app and the Model Validation tab of PR #73, and wraps the Pit Wall page.

| Tab | The question it answers | What it shows |
|---|---|---|
| **Pit Wall** | Box now or stay out? | Real 2025 pit battles, lap by lap: the call (box now at 50% or more, marginal at 25 to 50%, stay out under 25%), the chance, the two cars and a Reveal of what happened in that one battle. |
| **What-if** | How does the gap change the odds? | Set the gap, the rival's response and recent pace (five weak-evidence inputs under *More conditions*); one big chance, its likely range and the chance across every gap. |
| **Accuracy** | Did it hold up on races it never saw? | The saved locked scores: predicted against happened for 2025 and 2026, a calibration chart and the comparison with the gap-only model. |

![What-if tab](screenshot_whatif.png)

## Run it

From the repository root:

```sh
Rscript -e "shiny::runApp('R/dashboard', launch.browser = TRUE)"
Rscript R/dashboard/test_dashboard.R    # Pit Wall and Accuracy tabs: 13 checks
Rscript R/explorer/test_explorer.R      # What-if model and tab: 34 checks
Rscript R/pitwall/test_pitwall.R        # Pit Wall page: 21 checks
```

`shiny::runApp('R/explorer')` still works and opens the same dashboard. Packages:
`shiny`, `bslib`, `ggplot2`, `data.table`. No raw data is needed.

## Where things come from

* **Pit Wall** is the offline class page `R/pitwall/pit_wall_assistant.html`, shown in the
  tab as is (`?embed=1` hides its own title). One page, so the class copy and the tab
  cannot drift apart. It still opens offline by double-clicking it.
* **What-if** uses `R/explorer/model.R` unchanged: it refits the models on the 2018 to
  2023 training pairs at start-up, as the report's window does. Pit Wall and Accuracy use
  the same model frozen on 2018 to 2024, so the two can differ by a point or two.
* **Accuracy** reads only committed result files (`R/output/locked/heldout_scores.csv`,
  `evaluation/locked_results/*/calibration.csv` and `metric_intervals.csv`, plus the
  training, tuning and season-CV summaries). It scores nothing. Its content follows
  Aiden's Model Validation tab (PR #73), redesigned; the verification receipt from that
  PR is not carried over (the three test scripts above are the checks).

## Design

The look follows financial apps (Robinhood, Fey, Origin, Wealthsimple, Mercury, Stripe,
Quicken on Mobbin): big numbers in a light weight with the unit muted, small tracked mono
labels, thin black line charts with a soft area below and the axis on the right, dashed
reference lines labelled at the edge, a hover crosshair, hairline "key statistics" rows
instead of boxed cards, and predicted-vs-happened bars in the style of estimate-vs-actual
charts. Colour is kept for meaning only: green and red for better or worse, amber for a
caution. The What-if controls sit in a ticket on the right, like an order panel; the
rival's response is a pill switch under the chart. Every caveat is kept, in hover text
(the dotted labels and the dot notes) or a closed row.

Charts are drawn in the browser by `www/charts.js` from a JSON spec the server sends
(no ggplot). Fonts: Geist and Geist Mono (`www/fonts`, SIL Open Font License, `OFL.txt`).
