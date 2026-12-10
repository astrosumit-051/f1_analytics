# Pit Wall Assistant (class demo)

What the model is for, on a real race: pick a 2025 race and one pit battle (two
cars), step through the laps before the stop, and the screen gives the race engineer's
call for "box at the end of this lap": **box now** (50% or more), **marginal** (25 to
50%) or **stay out** (under 25%), with the chance the undercut sticks. At the lap the
team really boxed, press **Reveal** and the page plays out the pit stops and shows what
happened.

![Pit Wall Assistant](screenshot.png)

It is also the **Pit Wall tab** of the dashboard (`R/dashboard`, issue #79), which shows
this same file. Since #79 the page uses the dashboard's look (after financial apps: Geist
type, one big light-weight number, a thin line chart with the axis on the right, the inputs
as hairline rows in a panel beside it), has one chart with a Chance / Gap switch, and keeps
the caveats in hover text; `?theme=dark` gives a dark version.

## Open it in class

Double-click `pit_wall_assistant.html`. It is one file with the data inside, no
external scripts or network calls (`build_page.R` inlines the Geist fonts from
`R/dashboard/www/fonts`), so it works offline in any browser. No R is
needed to present it.

Keys: `←` `→` step a lap, `Space` play, `R` reveal, `N` next battle, `S` random battle (`?` lists them).
Click a chart to jump to a lap. `pit_wall_assistant.html?battle=2025_22:hamilton:29:hulkenberg:30`
opens one battle directly.

## Rebuild it

```sh
Rscript R/pitwall/build_data.R <path to F1_Pit_Wall_2018_2026>   # about 30 s: data/pitwall_2025.json
Rscript R/pitwall/build_page.R                                   # pit_wall_assistant.html
Rscript R/pitwall/test_pitwall.R                                 # 21 checks, committed files only
```

Packages: `data.table`, `jsonlite`. The raw snapshot is read only by `build_data.R`
and never committed; `data/pitwall_2025.json` is the small derived file the page uses
(gaps, positions, tyres and chances for 130 battles in 20 races).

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
* **The reveal** shows that battle's recorded result only. The page computes no 2025
  score or rate (DECISIONS D-020). The only 2025 summary it quotes is the recorded
  locked result: about 23% predicted on average against 16.7% observed, so the model
  runs a little optimistic. Say so if a call goes the wrong way in class.

## How far to trust a lap's chance (issue #76)

Train-only checks (`analysis/sensitivity/model_checks.py`) found that the gap, the
rival's delay and recent pace hold up, cars between matters as a step at 2 cars rather
than a steady rise, and tyre-age difference, rejoin traffic and track temperature are
not confirmed. The page now:

* marks those three input tiles "weak";
* shows a red note when a lap has more cars between than any 2018 to 2024 fitting pair
  within 0.5 s of that gap ("no data behind it");
* shows an amber "read this chance as rough" note when a lap has 3 or more cars between,
  or when tyre-age difference, recent pace, track temperature, passing rate or pit-lane
  time is outside the 1st to 99th percentile of the fitting pairs.

`build_page.R` builds that support table from the committed pairs file (2018 to 2024
core rows, features only) and puts it in the page. No chance changed. The featured
Las Vegas example (82% at lap 28) gets the amber note: the 17 °C track is colder than
99% of fitting pairs.
