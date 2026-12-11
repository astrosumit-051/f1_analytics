# Pit Wall (class demo)

What the model is for, on a real race: pick a 2025 race and one pit battle (two
cars), step through the laps before the stop, and the screen gives the race engineer's
call for "box at the end of this lap": **box now** (50% or more), **marginal** (25 to
50%) or **stay out** (under 25%), with the chance the undercut sticks. At the lap the
team really boxed, press **Reveal** and the replay plays out the pit stops and shows
what happened.

![Pit Wall tab](screenshot.png)

It is the **Pit Wall tab** of the Shiny dashboard (`R/dashboard`). Since issue #82 it is
plain R Shiny (`R/dashboard/pitwall_tab.R`) reading CSV files written by R. Before #82 it
was a standalone HTML page that read the same data from a JSON file, so it could be
opened in class without R; that page is gone (it is in git history before #82).

## Open it in class

```sh
Rscript -e "shiny::runApp('R/dashboard', launch.browser = TRUE)"   # or open R/dashboard/app.R in RStudio and press Run App
```

Keys on the Pit Wall tab: `←` `→` step a lap, `Space` play, `R` reveal, `N` next battle,
`S` random battle (`?` lists them). Click the chart to jump to a lap.
`http://127.0.0.1:<port>/?battle=2025_22:hamilton:29:hulkenberg:30` opens one battle directly.

## Files

| File | What it is |
|---|---|
| `build_data.R` | Rebuilds the data from the raw snapshot (about 30 s). |
| `pitwall_data.R` | Reads and writes the CSV files; the support table and the "rough estimate" note. |
| `data/battles.csv` | One row per 2025 core pit battle (130): the two cars, the laps, the frozen chance. |
| `data/laps.csv` | One row per battle and lap (2,237): gap, positions, tyres; on decision laps also the model's inputs and chances. |
| `data/meta.csv` | Model, outcome, fitting pairs and races, share of one-lap responses. |
| `data/results_2025.csv` | Each battle's recorded result, read one battle at a time for the Reveal only (D-020). |
| `test_pitwall.R` | 23 checks on the data, committed files only. |

## Rebuild it

```sh
Rscript R/pitwall/build_data.R <path to F1_Pit_Wall_2018_2026>   # about 30 s: data/*.csv
Rscript R/pitwall/test_pitwall.R                                 # 23 checks
Rscript R/dashboard/test_dashboard.R                             # the tab itself
```

Packages: `data.table` (and `shiny`, `bslib`, `ggplot2` for the dashboard). The raw
snapshot is read only by `build_data.R` and never committed.

## What the numbers are

* **The model** is the frozen `final_v1`: refitted on the 2018 to 2024 core pairs
  exactly as `R/09_tune_freeze.R` does (D-012), outcome `success_h3` (ahead at the end
  of the later out-lap and for 3 more laps). Nothing is fitted on 2025 or 2026.
* **Each lap's chance** uses the features the pairs table would hold if that lap were
  the reference lap: gap, tyre-age difference, cars between, projected rejoin traffic,
  recent pace, track temperature, plus the circuit's pit-lane time and overtaking rate
  (`R/02_features.R`). Laps where the chaser is ahead or more than 6 s back get no
  chance (outside the model's range). Laps under yellow flags or a safety car are
  scored but noted, because the model was fitted on green-flag windows only.
* **The rival's response** is not known when the team boxes, so the big number blends
  "rival covers next lap" and "rival waits 2 to 3 laps" with the share of one-lap
  responses in 2018-2023 (57%). Both are shown below it.
* At each battle's real decision lap, with the rival's real response, the chance equals
  the frozen prediction in `R/output/frozen/predictions.csv`; the tests check all 130.
* **The reveal** shows that battle's recorded result only. Nothing computes a 2025
  score or rate (DECISIONS D-020). The only 2025 summary quoted is the recorded locked
  result: about 23% predicted on average against 16.7% observed, so the model runs a
  little optimistic. Say so if a call goes the wrong way in class.

## How far to trust a lap's chance (issue #76)

Train-only checks (`analysis/sensitivity/model_checks.py`) found that the gap, the
rival's delay and recent pace hold up, cars between matters as a step at 2 cars rather
than a steady rise, and tyre-age difference, rejoin traffic and track temperature are
not confirmed. The tab:

* does not show cars between at all (D-023): the frozen chance still uses each lap's
  recorded value, so every chance equals the locked-tested model, but it is not one of
  the inputs the screen explains;
* marks those three input tiles "weak";
* shows a red note when a lap has more cars running between the two than any 2018 to
  2024 fitting pair within 0.5 s of that gap ("no data behind it");
* shows an amber "read this chance as rough" note when a lap has 3 or more cars between,
  or when tyre-age difference, recent pace, track temperature, passing rate or pit-lane
  time is outside the 1st to 99th percentile of the fitting pairs.

`support_table()` in `pitwall_data.R` builds that table from the committed pairs file
(2018 to 2024 core rows, features only) when the app starts. The featured Las Vegas
example (82% at lap 28) gets the amber note: the 17 °C track is colder than 99% of
fitting pairs.
