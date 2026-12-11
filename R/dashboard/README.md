# Undercut dashboard (R Shiny)

One app, three tabs, built on the frozen model `final_v1` (issues #79, #82). It replaces
the separate explorer app, the Model Validation tab of PR #73 and the standalone Pit Wall
page.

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
Rscript R/dashboard/test_dashboard.R    # Pit Wall and Accuracy tabs: 21 checks
Rscript R/explorer/test_explorer.R      # What-if model and tab: 34 checks
Rscript R/pitwall/test_pitwall.R        # Pit Wall data: 23 checks
```

In RStudio, open `R/dashboard/app.R` and press **Run App**. `shiny::runApp('R/explorer')`
still works and opens the same dashboard. Packages: `shiny`, `bslib`, `ggplot2`,
`data.table`. No raw data is needed, and nothing in the app reads or writes JSON: every
input is a CSV file written by R.

## Where things come from

* **Pit Wall** is plain Shiny (`pitwall_tab.R`, issue #82). It reads the CSV files in
  `R/pitwall/data/`, which `R/pitwall/build_data.R` writes from the raw snapshot with the
  frozen model; the charts are ggplot2. A battle's recorded 2025 result is read only
  after its Reveal, one battle at a time (D-020).
* **What-if** uses `R/explorer/model.R` unchanged: it refits the models on the 2018 to
  2023 training pairs at start-up, as the report's window does. Pit Wall and Accuracy use
  the same model frozen on 2018 to 2024, so the two can differ by a point or two.
* **Accuracy** reads only committed result files (`R/output/locked/heldout_scores.csv`,
  `evaluation/locked_results/*/calibration.csv` and `metric_intervals.csv`, plus the
  training, tuning and season-CV summaries). It scores nothing. Its content follows
  Aiden's Model Validation tab (PR #73), redesigned; the verification receipt from that
  PR is not carried over (the three test scripts above are the checks).

## Design

Light theme for a projector; one accent (red) for the active tab and Reveal; blue for the
model, orange for the rival; one big number per tab; every caveat kept but moved into a
chip, a tooltip (hover the dotted labels) or a closed section. References: Mobbin
calculators (Amplitude, Kit, Dub) and analytics pages (Plausible, Framer) for the layout;
Datawrapper (titles that state the takeaway), Stephen Few (no gauges, greys plus one
accent), Distill (show detail on demand) and Kay et al. (uncertainty) for the charts.
