```{=openxml}
<w:p><w:r><w:br w:type="page"/></w:r></w:p>
```

# Appendix A: Technical details {-}

## A.1 Data {-}

The pipeline finds 7,933 pairs of stops within three laps of each other. Two- and
three-lap delays are pooled because 2025 has only 13 three-lap pairs. Of the 91
missing training outcomes, 34 come from a deleted lap time, 41 from a yellow flag,
safety car or red flag, 10 from another stop and 6 from a retirement. The
no-response rate in Section 2.6 counts each of 1,761 clean training chaser stops (111
races) once per rival up to 6 s ahead on the same stop cycle.

## A.2 Window crossings {-}

| Chance falls below | Rival waits 1 lap | Rival waits 2 or 3 laps |
| --- | --- | --- |
| 50%, plain pair | 0.85 s (0.41 to 1.55) | 1.28 s (0.54 to 2.17) |
| 25%, plain pair | 1.87 s (1.21 to 2.64) | 2.63 s (1.66 to 4.66) |
| 50%, averaged over real pairs | 0.91 s (0.39 to 1.42) | 1.43 s (0.73 to 2.04) |
| 25%, averaged over real pairs | 2.08 s (1.52 to 2.62) | 3.29 s (2.29 to 4.90) |

Table: Table A1. Window crossings in training, common lap, with 95% intervals from 1,000 whole-race bootstrap refits.

The averaged curve keeps each real training pair's other inputs, changes only its gap,
and averages the predicted chances. At 3 s it gives 16% for a one-lap answer and 27%
for a longer one, against 13% and 22% for the plain pair.

## A.3 Model checks on the training seasons {-}

| Model | Terms | Log loss | Brier | Calibration slope |
| --- | --- | --- | --- | --- |
| Gap only | 4 | 0.488 | 0.156 | 0.88 |
| Gap + delay | 6 | 0.479 | 0.154 | 0.86 |
| Gap + delay + recent pace | 7 | 0.464 | 0.147 | 0.85 |
| Primary model | 12 | 0.475 | 0.156 | 0.74 |
| Final model | 14 | 0.463 | 0.150 | 0.74 |

Table: Table A2. Leave-one-season-out scores (three-lap outcome, 473 pairs, 90 races). Terms count the intercept and, for the two mixed models, the race spread.

The final model's in-sample log loss is 0.422 against 0.463 out of sample. Each input
added alone to the gap and delay: recent pace (likelihood-ratio p < 0.001), cars
between (p < 0.001) and tyre-age difference (p = 0.006) add information; track
temperature is borderline (p = 0.046); rejoin traffic, pit-lane time and overtaking
difficulty do not (p > 0.1). Binning shows a step at two cars for cars between (p =
0.006) and no departure from a straight line for pace or tyre age. A post-2022 term
added to gap and delay is -0.44 (standard error 0.25). Variance inflation factors are
at most 1.25, and no important coefficient changes sign when any season is left out.

## A.4 The 2025 test in detail {-}

| Outcome | Pairs (races) | Model | Log loss | Brier | Mean predicted | Observed |
| --- | --- | --- | --- | --- | --- | --- |
| Three-lap | 114 (19) | gap only | 0.407 | 0.124 | 22.6% | 16.7% |
| | | final | 0.379 | 0.123 | 23.4% | 16.7% |
| Common lap | 107 (18) | gap only | 0.436 | 0.136 | 23.4% | 19.6% |
| | | final | 0.420 | 0.138 | 24.6% | 19.6% |

Table: Table A3. Scores on the 2025 locked test.

In the lowest forecast group, the final model predicted 8.5% on average and 2 of 61
pairs (3.3%) succeeded. In 2026, the final model's log loss is 0.382 against 0.401 for
the gap-only curve; the failed 97.8% pair alone adds 0.087 to it.

## A.5 Extensions {-}

- **Stop time.** -0.75 per standard deviation of extra pit-lane time (1.89 s), or
  -0.40 per second. For a two-to-three-lap answer, the one-in-four margin is 4.9 s at
  a 1 s gap and 2.0 s at 2 s.
- **Defender's view.** Matched on season, gap band and tyre-age difference, a one-lap
  undercut held in 17% of matched pairs against 30% for a two-to-three-lap wait (104
  pairs per group), 17% against 13% for a same-lap stop (74) and 20% against 10% when
  the leader stopped first (126).
- **Tyre choice.** Middle against hardest compound: coefficient 0.12, standard error
  0.18. **Safety car:** most such pairs have interrupted follow-ups, so only counts are
  reported.
- **Simulation.** 4,000 cycles for each of 528 scenarios, drawing coefficients, a real
  training situation and a race effect. A 3 s gap gives 17% (one lap) and 31% (two or
  three laps). The observed training rate fell inside the simulation's middle 90% in
  all 12 gap and delay bands, an in-sample check only.
- **Car and driver strength.** Log loss against the final model in season
  cross-validation: car race pace -0.005 (-0.014 to +0.005), car grid position
  -0.004, constructor standings -0.002, driver against teammate about 0.
