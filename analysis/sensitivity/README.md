# Training-season sensitivity checks (issue #55)

These scripts back the checks in the project audit of November 28, 2026 and the
sensitivity paragraphs of the report. They are training-season sensitivities, not
held-out evidence.

- Outcome columns (`success_*`, `signed_gap_comparison_sec`, `horizon3_status`,
  no-response) are read for 2018 to 2023 only.
- For 2024 to 2026 the scripts write counts of rows by split and reason, feature
  ranges and the frozen predictions, all of which the holdout rules allow. Every
  outcome column is dropped from those rows first.
- Nothing here refits, rescores or re-slices the frozen models or the locked 2025 and
  2026 results. `final_v1` is refitted on training rows only, exactly as
  `evaluation/training_runs/` does.

Run from the repository root:

```sh
python analysis/sensitivity/window_checks.py               # about 15 minutes, 1,000 race-bootstrap refits
python analysis/sensitivity/model_checks.py               # about 10 seconds: where final_v1 breaks down (issue #76)
python analysis/sensitivity/raw_checks.py <F1_Pit_Wall_2018_2026>   # raw snapshot path; never committed
python -m pytest analysis/sensitivity -q
```

The raw snapshot's SHA-256 hashes are in `data/raw_snapshot.sha256`.

## Outputs (`output/`)

| File | What it holds |
| --- | --- |
| `averaged_window.csv`, `averaged_crossings.csv`, `averaged_window.png` | `final_v1` window at the median profile (the report's curve, same numbers as `evaluation/training_runs/`) and averaged over the real training pairs of each delay group, with 95% whole-race bootstrap ranges (seed 355) |
| `horizon_window.csv`, `horizon_crossings.csv`, `horizon_rates.csv`, `horizon_window.png` | `final_v1` refitted on the 0, 3 and 5-lap outcomes over the 434 training pairs where all three are known, plus how often a lead held |
| `season_cv.csv`, `season_cv_by_season.csv` | Leave-one-season-out log loss and Brier score of five models, with race-bootstrap intervals on the difference from the gap-only curve |
| `condition_shifts.csv`, `condition_coefficients.csv` | How the 50% and 25% crossings move when one decision-time feature changes |
| `feature_support.csv`, `extreme_predictions.csv` | Training feature ranges, held-out pairs outside them, and the most confident frozen predictions (features only) |
| `exclusion_reasons_by_split.csv`, `missing_h3_by_split.csv` | Why pairs leave the cohort or lack a 3-lap outcome, with local yellows and deleted laps separated (counts by split) |
| `train_excluded_rates.csv`, `train_missing_outcomes.csv` | Training only: immediate success of yellow-only and deleted-lap exclusions, and missing outcomes that are known failures |
| `traffic_proxy.csv` | Training only: projected rejoin traffic (D-006) against the traffic actually met |
| `no_response_rate.csv` | Training only: how often a rival on the same stop cycle responded within three laps (D-016) |
| `model_checks_cv.csv` | Leave-one-season-out log loss, Brier score and calibration slope for gap-only, gap + delay, gap + delay + recent pace, `primary_v1` and `final_v1` (`success_h3`), with a race-bootstrap interval for each difference against `final_v1` (issue #76) |
| `model_checks_feature_evidence.csv` | `final_v1` coefficients per SD with 95% intervals, each feature's likelihood-ratio test added alone to gap + delay, and a verdict |
| `model_checks_cars_between.csv` | Training pairs and success rate by cars between (0, 1, 2+) and gap band, and the most cars between in each band |
| `model_checks_season_drift.csv`, `model_checks.json` | Observed rate per training season against the mean leave-one-season-out prediction; share of pairs with 2+ cars between per split (features only); successes per term and the post-2022 shift |
