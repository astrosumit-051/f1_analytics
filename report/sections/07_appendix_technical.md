```{=openxml}
<w:p><w:r><w:br w:type="page"/></w:r></w:p>
```

# Appendix A: Technical details {-}

## A.1 Data and outcomes {-}

The pipeline finds 7,933 pairs. Of the 1,558 pairs that meet the other core
conditions, 192 are excluded for local yellow flags alone, 217 for a safety car,
virtual safety car or red flag, 114 for a lap deleted for track limits, 55 for rain,
47 for a non-dry compound and 11 for incomplete laps. Two- and three-lap delays are
pooled because 2025 has only 13 three-lap pairs. Teammate pairs (393 of 3,157 clean
pairs) are used only as a sensitivity check.^[`analysis/sensitivity/output/exclusion_reasons_by_split.csv`.]

In training, 473 of the 564 core pairs have a complete three-lap outcome (91 missing)
and 449 have a complete common-lap outcome. Of the 91 missing, 73 belong to chasers
already behind at the later out-lap. Leaving all missing outcomes out gives a success
rate of 22.8%, a two-part estimate that uses those known failures gives 21.9%, and
counting them all as failures gives 19.8%.^[`analysis/sensitivity/output/train_missing_outcomes.csv`.]
A separate check recomputed the clocks, gaps, tyre-age differences, cars between and
all five outcomes for the 564 training pairs from the raw laps: 6,768 values, with no
disagreement.^[`evaluation/audit_validity.py`, `evaluation/audit_2026_12_09.json`.]

The window is a conditional probability: the chance of success given the gap and
features, *if* the rival stops one (or two to three) laps later and the cycle stays
clean. The no-response rate in section 2 comes from 1,761 clean training chaser stops
in 111 races.^[`analysis/sensitivity/output/no_response_rate.csv` (decision D-016).]

## A.2 Model and selection {-}

The model is a logistic regression for success with a normal random intercept for each
race, fitted by maximum likelihood with 25-node Gauss-Hermite quadrature. The gap
enters as a natural cubic spline with three degrees of freedom, and the delay as a
shift plus a delay-by-gap slope. Predictions integrate out the race intercept. The
gap-only baseline is the same spline in a plain logistic regression.^[`models/core.py`; R version `R/03_model.R`.]

| Model | 2024 log loss | 2024 Brier |
| --- | --- | --- |
| Gap-only baseline | 0.470 | 0.150 |
| Primary model | 0.422 | 0.136 |
| + era | 0.426 | 0.139 |
| + recent pace difference | 0.415 | 0.132 |
| + track temperature | 0.417 | 0.133 |
| **+ pace + temperature (final model)** | **0.411** | **0.129** |

Table: Scores on 2024 (139 pairs, 18 races; lower is better).^[`models/output/tuning/tune_metrics.csv`.]

The primary model's gain over the baseline is clear (log-loss difference 0.048, race
bootstrap 95% interval 0.012 to 0.089). The further gains from pace and temperature
are within the noise but met the rule fixed in advance. Standardised coefficients
for the final model fitted on 2018 to 2023, with standard errors: two-to-three-lap
delay 1.00 (0.31); tyre-age difference -0.26 (0.16); cars between 0.43 (0.14); recent
pace difference -0.57 (0.16); track temperature -0.20 (0.15); pit-lane median, rejoin
traffic and overtaking difficulty each within one standard error of zero; race SD
0.50.^[`models/output/coefficients.csv`.]

## A.3 Window intervals and checks {-}

| Chance falls below | Rival waits 1 lap | Rival waits 2 or 3 laps |
| --- | --- | --- |
| 50%, plain pair | 0.85 s (0.41 to 1.55) | 1.28 s (0.54 to 2.17) |
| 25%, plain pair | 1.87 s (1.21 to 2.64) | 2.63 s (1.66 to 4.66) |
| 50%, averaged over real pairs | 0.91 s (0.39 to 1.42) | 1.43 s (0.73 to 2.04) |
| 25%, averaged over real pairs | 2.08 s (1.52 to 2.62) | 3.29 s (2.29 to 4.90) |

Table: Window crossings in training, common lap, with 95% intervals from 1,000 whole-race bootstrap refits.^[`R/output/training_runs/common_h3/crossing_intervals.csv` and `R/output/sensitivity/averaged_crossings.csv`.]

In the "what moves the window" table, recent pace has coefficient -0.61 per standard
deviation (z = -3.8) and cars between +0.39 (z = 2.7).^[`analysis/sensitivity/output/condition_shifts.csv`.]
Judging success at the later out-lap would move the one-lap 25% crossing from 1.77 s
to 2.08 s, and judging it at five laps would move it to 1.70 s (434 pairs with all
three outcomes).^[`analysis/sensitivity/output/horizon_crossings.csv`.] Leaving out
one training season at a time, the final model's log loss is 0.025 lower than the
gap-only curve's (95% interval -0.057 to +0.006).^[`R/output/sensitivity/season_cv.csv`.]

Train-only model checks for Section 4.3, `success_h3`, 473 pairs, leave one season
out:^[`analysis/sensitivity/output/model_checks_cv.csv`, `model_checks_feature_evidence.csv`, `model_checks_bins.csv`, `model_checks_cars_between.csv`, `model_checks_season_drift.csv` and `model_checks.json`, from `analysis/sensitivity/model_checks.py`.]

| Model | Terms | Log loss | Brier | Calibration slope |
| --- | --- | --- | --- | --- |
| Gap only | 4 | 0.488 | 0.156 | 0.88 |
| Gap + delay | 6 | 0.479 | 0.154 | 0.86 |
| Gap + delay + recent pace | 7 | 0.464 | 0.147 | 0.85 |
| Primary model | 12 | 0.475 | 0.156 | 0.74 |
| Final model | 14 | 0.463 | 0.150 | 0.74 |

Table: Leave-one-season-out scores on the training seasons. Terms count the intercept and, for the two mixed models, the race SD.

The final model's in-sample log loss is 0.422 against 0.463 out of sample. Each
feature added alone to gap and delay: recent pace (likelihood-ratio p < 0.001), cars
between (p < 0.001) and tyre-age difference (p = 0.006) add information; track
temperature is borderline (p = 0.046); rejoin traffic, pit-lane time and overtaking
difficulty do not (p > 0.1). In the full model only recent pace, cars between and the
delay have 95% intervals that exclude zero. Five-band binning shows no departure from a
straight line for pace and tyre age, but a step at two cars for cars between (band indicators added to
the straight line: p = 0.006). A post-2022 indicator added to gap and delay is -0.44
(standard error 0.25). Variance inflation factors are at most 1.25, and no coefficient
that matters changes sign when any one training season is left out.

## A.4 Held-out seasons {-}

| Outcome | Pairs (races) | Model | Log loss | Brier | Mean predicted | Observed |
| --- | --- | --- | --- | --- | --- | --- |
| Three-lap | 114 (19) | gap only | 0.407 | 0.124 | 22.6% | 16.7% |
| | | final | 0.379 | 0.123 | 23.4% | 16.7% |
| Common lap | 107 (18) | gap only | 0.436 | 0.136 | 23.4% | 19.6% |
| | | final | 0.420 | 0.138 | 24.6% | 19.6% |

Table: Scores on the 2025 locked test.^[`evaluation/locked_results/test/`; receipt `evaluation/locked_receipts/test.json` (decisions D-012 and D-013).]

The log-loss differences are -0.028 (-0.078 to +0.020) for the three-lap outcome and
-0.015 (-0.071 to +0.033) at the common lap, from 2,000 race-bootstrap resamples. The
final model expected about 26.7 successes against 19 observed. In 2026 (scored once,
no refit), the final model's log loss is 0.382 against 0.401 for the gap-only curve,
and 7 of 44 pairs succeeded (95% Wilson interval 7.9% to 29.4%). One failed pair given
97.8% adds 0.087 to that log loss; its tyre-age difference of -33 laps is outside the
training range of -25 to +24.^[`evaluation/locked_results/transfer/`; `analysis/sensitivity/output/feature_support.csv`.]

## A.5 Extensions {-}

All extensions use training seasons only and are model-based or descriptive.

1. **Stop time.** Each extra second of pit-lane time over the race median lowers the
   log-odds by 0.40.^[`analysis/extensions/execution/output/`.]
2. **Defender's view.** Matched on season, gap band and tyre-age difference, the
   ordering of the delay groups is unchanged.^[`analysis/extensions/defender/results/train/`.]
3. **Tyre choice.** Middle against hardest compound: coefficient 0.12, standard error
   0.18 (386 pairs).^[`analysis/extensions/tyre_choice/output/coefficients.csv`.]
4. **Safety car and VSC.** Most such pairs have interrupted follow-ups, so only counts
   are reported. Yellow-only cycles were ahead at the out-lap in 46% of 133 pairs,
   against 26% in the core.
5. **2026 transfer.** See A.4.
6. **Interactive view.** An R Shiny app in `demo/` shows the window for a chosen gap
   and delay.
7. **Simulation.** 4,000 cycles for each of 528 scenarios, drawing coefficients, a real
   training situation and a race effect. With a normal stop, a 3 s gap gives 17% (one
   lap) and 31% (two or three laps).^[`R/11_simulate.R`.]
8. **Car and driver strength.** Season cross-validation, log loss against the final
   model (negative is better): car race pace -0.005 (-0.014 to +0.005), car grid
   position -0.004, constructor standings -0.002, driver against teammate about 0.
   A car 0.5% faster moves the one-lap 25% point from 1.83 s to 2.11 s, and 0.5%
   slower to 1.56 s.^[`R/output/extensions/car_driver/`.]
