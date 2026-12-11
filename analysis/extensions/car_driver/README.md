# Extension 8: car and driver strength (issue #66)

Does the strength of the two cars, or of the two drivers, change the chance that an
undercut sticks, once the final model's features are known? Training seasons
2018-2023 only; `final_v1` is not changed (DECISIONS D-019).

```sh
python analysis/extensions/car_driver/strength.py <path to F1_Pit_Wall_2018_2026>
python analysis/extensions/car_driver/analyze.py
Rscript R/analysis.R <path to F1_Pit_Wall_2018_2026>        # the R translation (step 6b); the report quotes it
```

`strength.py` reads `sessions/*/results.csv` and `all_laps_enriched.csv` and writes one
row per team and per driver per race (`output/team_race.csv`, `output/driver_race.csv`).
Every measure uses only earlier races:

| Measure | Built from | Early-season rule |
| --- | --- | --- |
| `car_pace5_era` (headline) | team's better driver's median clean lap, % off the race's fastest driver, mean of the last 5 races | carries over from last season, restarts at the 2022 rules |
| `car_pace5` | same, never restarts | carries over |
| `car_grid5(_era)` | team's mean grid slot, last 5 races (stand-in for qualifying, which the snapshot lacks; includes penalties) | as above |
| `champ_rank` | constructor rank on race points earlier in the season | round 1: last season's final rank |
| `drv_tm_pace10`, `drv_tm_grid10` | driver minus teammate, median of the last 10 races | needs 3 races |

`analyze.py` joins them to the core training pairs as chaser minus leader and writes:

| File | What it is | Status |
| --- | --- | --- |
| `pair_features.csv` | the measures per pair (no outcomes) | |
| `cv_scores.csv` | leave-one-season-out log loss of `final_v1` plus each measure; difference from `final_v1` with a 95% whole-race bootstrap range | model-based |
| `coefficients.csv` | each measure's coefficient per training SD, and the race SD | model-based |
| `crossings.csv` | 50% and 25% points when the chaser's car is equal, 0.5% faster or slower | assumption-based |
| `observed_by_band.csv` | observed success by car-pace and driver-pace band, Wilson intervals | descriptive |
| `context.csv` | median car-pace gap in undercut pairs vs any two teams in a race | descriptive |

Headline (R run, `R/output/extensions/car_driver/`): car race pace lowers the
cross-validated log loss by 0.005 on the 3-lap outcome (range −0.014 to +0.005) and by
0.010 at the common lap (−0.028 to +0.007); grid position and standings do less; the
driver measures add little. Observed common-lap success: 33% when the chaser's car
had been more than 0.3% faster, 21% when matched, 16% when slower.

Not tested on held-out seasons: 2025 and 2026 were scored once with the frozen model,
and 2024 chose that model. Python and R agree on every table (`Rscript R/tests.R verify`);
bootstrap ranges differ only by random draws.
