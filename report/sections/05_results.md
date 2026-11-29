# Results

## The undercut window in the training seasons

::: {custom-style="Takeaway"}
**In plain terms.** From 1 s behind, an undercut is close to a coin flip. From 3 s behind the model gives it 13% when the rival answers a lap later and 22% when the rival waits longer. A chaser that has been faster in the laps before the stop, or that has other cars between it and the rival, has a wider window.
:::

![The undercut window (left), the comparison groups (middle) and rival no-response records (right), 2018 to 2023 training races. Curves: final model, common-lap outcome, other features at their training medians (no car between the two drivers, equal tyre ages, median recent pace and track temperature); bands: pointwise 95% intervals from 1,000 whole-race bootstrap refits.](figures/undercut_window.png)

The window is judged at the common lap, so that one-lap and two-to-three-lap delays
are compared at the same point in the race. The curves hold every other feature at its
training median. That describes one narrow pair: no car between the two drivers, equal
tyre ages, and median recent pace and track temperature. For that pair the final model
gives these chances, with 95% bootstrap ranges in
brackets:^[`figures/training/displayed_grid.csv` and
`evaluation/training_runs/common_h3/window_grid.csv`.]

| Starting gap | Rival waits 1 lap | Rival waits 2–3 laps |
| --- | --- | --- |
| 0.5 s | 60% (39–85%) | 70% (46–90%) |
| 1.0 s | 46% (30–69%) | 57% (38–79%) |
| 2.0 s | 23% (13–37%) | 34% (19–53%) |
| 3.0 s | 13% (6–21%) | 22% (11–37%) |
| 5.0 s | 6% (1–13%) | 12% (5–23%) |

Table: Chance of keeping the place for the median pair.

**Where the window closes.** For a one-lap delay the chance falls below 50% at a gap
of 0.85 s and below 25% at 1.87 s. If the rival waits two or three laps, these
crossings move out to 1.28 s and 2.63 s. For this pair, a one-lap undercut from more
than about 3 s behind has a chance below 15%. The bootstrap ranges are
wide:^[`evaluation/training_runs/common_h3/crossing_intervals.csv`. The one-lap 50%
crossing was found in 916 of 999 refits.]

| Chance falls below | Rival waits 1 lap | Rival waits 2–3 laps |
| --- | --- | --- |
| 50% | 0.85 s (0.42 to 1.50) | 1.28 s (0.45 to 2.16) |
| 25% | 1.87 s (1.29 to 2.71) | 2.63 s (1.68 to 4.70) |

Table: Gaps at which the chance falls below 50% and 25%, median pair, with 95% bootstrap ranges.

**For a typical pair the window is wider.** Two thirds of training pairs that start 4
to 6 s apart have at least one car between them (1.3 on average), and a car between
raises the chance (see below). Averaging the same fitted model over the real 2018 to
2023 pairs of each delay group, with only the gap changed, gives these
crossings:^[`analysis/sensitivity/output/averaged_crossings.csv` and
`averaged_window.csv`, 1,000 whole-race refits.]

| Chance falls below | Rival waits 1 lap | Rival waits 2–3 laps |
| --- | --- | --- |
| 50% | 0.91 s (0.40 to 1.41) | 1.43 s (0.62 to 2.00) |
| 25% | 2.08 s (1.55 to 2.67) | 3.29 s (2.28 to 4.88) |

Table: The same crossings averaged over the real training pairs.

At a 3 s gap the averaged chance is 16% (10% to 22%) for a one-lap delay and 27% (18%
to 36%) for two or three laps, instead of 13% and 22%. The median-profile curve stays
the reference, because the frozen model and the locked test were defined on it. The
averaged curve is the better guide to an average undercut.

![The window at the median profile (dashed) and averaged over the real 2018 to 2023 pairs of each delay group (solid, with its pointwise 95% bootstrap band). Final model, common-lap outcome, fitted on the training seasons.](../analysis/sensitivity/output/averaged_window.png)

**What shifts the window.** Two decision-time features move it clearly (common lap,
other features at the median profile):^[`analysis/sensitivity/output/condition_shifts.csv`.]

- *Recent pace.* If the chaser has been 0.5 s a lap slower than the rival over the
  last three laps, the 25% crossing for a one-lap delay moves in from 1.87 s to 1.31 s.
  If it has been 0.5 s faster, the crossing moves out to 2.57 s (coefficient −0.61 per
  standard deviation, z = −3.8).
- *Cars between.* One car between the two drivers moves it out to 2.20 s, and two cars
  to 2.61 s (+0.39 per standard deviation, z = 2.7).

The rival's delay matters as much: 2.63 s for two or three laps. Tyre-age difference,
track temperature and projected rejoin traffic each shift the crossing by about 0.3 s
for plausible changes (5 laps, 10 °C, one car). But each of these coefficients is
within 1.5 standard errors of zero, so the data cannot confirm those shifts, and the
traffic projection barely tracks the traffic actually met (section 7). Circuit
pit-lane time and overtaking difficulty make no visible difference (under 0.05 s).

**The primary outcome gives almost the same window.** Judged from the pair's own
later out-lap rather than the common lap, the crossings barely move: 0.96 s (0.44 to
1.50 s) and 1.81 s (1.34 to 2.41 s) for a one-lap delay, and 1.34 s (0.58 to 2.11 s)
and 2.58 s (1.69 to 4.63 s) for two or three
laps.^[`evaluation/training_runs/h3/crossing_intervals.csv`, 1,000 refits, none
failed.]

**The three-lap horizon (training sensitivity).** The proposal promised the curve for
other horizons, so that the result does not hang on one choice. On the 434 training
pairs with all three outcomes known (86 races), 26.5% were ahead at the later
out-lap, 22.4% stayed ahead for three more laps and 21.7% for five. About one
immediate gain in seven is lost within three laps (108 of 126 held, among the 473
pairs with a three-lap outcome), and almost nothing changes after that (94 of 97 still
ahead at five laps). Refitting the final model on each outcome over the same pairs
gives these 25% crossings:^[`analysis/sensitivity/output/horizon_crossings.csv`, which
also has the bootstrap ranges, and `horizon_rates.csv`.]

| Outcome judged | Rival waits 1 lap | Rival waits 2–3 laps |
| --- | --- | --- |
| At the later out-lap | 2.08 s | 2.71 s |
| Three laps later (primary) | 1.77 s | 2.50 s |
| Five laps later | 1.70 s | 2.45 s |

Table: The 25% crossing for three outcome horizons.

An immediate outcome would place the window about 0.3 s too far out. A longer one
would barely move it and would lose 39 more pairs to interrupted follow-ups. The 50%
crossings move more, because few pairs start within 1 s. Only training seasons are
used here; the held-out seasons were scored on three laps and are not rescored on
another horizon.

![The window at the median profile for outcomes judged at the later out-lap (dotted), through three more laps (solid, the primary outcome) and through five (dashed), final model refitted on the same 434 training pairs.](../analysis/sensitivity/output/horizon_window.png)

**Observed rates agree with the curve.** One-lap undercuts kept the place in 56% of
pairs that started within 1 s, 31% at 1 to 2 s, 24% at 2 to 3 s and 7% to 12% beyond
3 s. Same-lap stops (18% at 1 to 2 s) and stops where the rival went first (19% at 1
to 2 s) did worse than undercuts in every gap band up to
3 s.^[`figures/training/observed_by_gap.csv`, descriptive.] The right panel of the
first figure shows rival no-response records as counts; section 3 gives the rate for
rivals on the same stop cycle.

**How much the extra terms should help.** Leaving out one training season at a time
and predicting it from the other five gives an honest expectation for a new season.
Against the gap-only curve, the final model's log loss is 0.025 lower for the primary
outcome (difference −0.025, race-bootstrap 95% interval −0.056 to +0.007) and 0.014
lower at the common lap (−0.044 to +0.015). It is ahead in five of the six seasons on
the primary outcome. About a third of that gain comes from the delay terms (0.009),
half from recent pace and track temperature (0.012), and 0.004 from the circuit and
traffic terms.^[`analysis/sensitivity/output/season_cv.csv` and
`season_cv_by_season.csv`.] The out-of-bag check on the bootstrap refits points the
same way at the common lap (median log loss 0.497 against
0.500).^[`evaluation/training_runs/common_h3/out_of_bag_intervals.csv`.]

## Model selection on 2024

2024 was used to choose the model, so its scores are optimistic. The final model's
2024 log loss is 0.059 lower than the gap-only baseline's, and its Brier score 0.021
lower,^[`models/output/tuning/tune_metrics.csv`.] more than twice the gain the
season-by-season check predicts for a new season.

## Locked test on 2025

::: {custom-style="Takeaway"}
**In plain terms.** On a season the model had never seen, the extra features may have helped a little, but one season of races is too few to prove it. Both models also expected undercuts to work somewhat more often than they did in 2025, and that difference could be chance.
:::

Both models were frozen after a refit on 2018 to 2024 and scored once on the 2025
races. The model, its inputs and the test code were pinned by hash before the run, and
the run was not repeated. Rows without a complete outcome are dropped and
counted.^[Decisions D-012 and D-013. Results: `evaluation/locked_results/test/`.
Receipt: `evaluation/locked_receipts/test.json`.]

| Outcome | Pairs (races) | Model | Log loss | Brier | Mean predicted | Observed |
| --- | --- | --- | --- | --- | --- | --- |
| Sustained | 114 (19) | gap only | 0.407 | 0.124 | 22.6% | 16.7% |
| | | final | 0.379 | 0.123 | 23.4% | 16.7% |
| Common lap | 107 (18) | gap only | 0.436 | 0.136 | 23.4% | 19.6% |
| | | final | 0.420 | 0.138 | 24.6% | 19.6% |

Table: Scores on the 2025 locked test.

**The final model is not clearly better than the gap-only curve on 2025.** Its log
loss is 0.028 lower for the primary outcome (race-bootstrap 95% interval −0.078 to
+0.020, 2,000 resamples) and 0.015 lower at the common lap (−0.071 to +0.033). Both
intervals include zero. Brier scores are essentially equal: the differences are
−0.002 (−0.021 to +0.018) and +0.002 (−0.019 to
+0.021).^[`evaluation/locked_results/test/metric_intervals.csv`.] With 114 pairs from
19 races, the test cannot separate the two models. The gain seen on 2024 points the
same way but is not confirmed. Its size is what the training seasons predicted: the
season-by-season check expected a gain of about 0.025 (0.014 at the common lap), and
2025 delivered 0.028 (0.015). With an interval half-width of about 0.05, a test of
this size could not have confirmed a gain that small.

![Held-out seasons at a glance: log loss of the final model minus the gap-only curve (left of zero favours the final model). 2025 and 2026 show 95% race-bootstrap intervals (2,000 resamples). 2024 is the season the final model was chosen on, with both models fitted on 2018 to 2023, so its point is optimistic and has no interval. The advantage shrinks after selection and every interval crosses zero.](figures/heldout_scoreboard.png)

![Mean predicted success rate against the observed rate, three-lap outcome. In 2024 both models matched the observed 23%; in 2025 undercuts worked less often (16.7%, 95% interval 11% to 25%) than both models predicted (about 23%), a gap the sample cannot establish; in 2026 the final model predicts 17.4% and the gap-only curve 22.5% against an observed 15.9%, and both sit inside the observed share's 95% interval (8% to 29%).](figures/predicted_vs_observed.png)

**Both models predicted more successes than 2025 delivered, but the sample cannot
establish it.** Of 114 pairs, 19 kept the place (16.7%, 95% Wilson interval 10.9% to
24.6%). Both mean predictions, 23.4% for the final model and 22.6% for the gap-only
curve, sit inside that interval. The final model expected about 26.7 successes
against 19 observed, z about −1.7 before allowing for pairs in the same race, so the
over-prediction is suggestive, not established. It is largest among the 23 pairs the
final model gave about 45% or more: they kept the place in 39% of cases against a
predicted 55%. In the lowest bin the final model predicted 8.5%, and 2 of 61 pairs
(3.3%) kept the place.^[`evaluation/locked_results/test/calibration.csv`.]

![Calibration on 2025 and 2026, three-lap outcome: mean predicted probability against the observed share in five bins, with the number of pairs in each bin and 95% Wilson intervals computed from the committed bin counts. Most bins are consistent with the diagonal. Most pairs sit in the lowest bin, where the final model's 8.5% against 3.3% in 2025 is small in points but a ratio of about 2.6; the bins above 40% hold one to sixteen pairs each.](figures/calibration_2025_2026.png)

**The frozen window.** These crossings are read from the frozen curves, so they
describe the model fitted on 2018 to 2024, not a 2025 refit. At the common lap, as in
the training window above, the chance falls below 50% at 1.05 s and below 25% at
2.01 s for a one-lap delay, and at 1.24 s and 2.75 s for two or three laps. The
primary outcome gives 1.07, 1.89, 1.26 and 2.65 s.^[`evaluation/locked_results/test/crossings.csv`;
bootstrap ranges in `data/derived/frozen/crossing_intervals.csv`.] If the 2025
over-prediction is real, that season's window was narrower, but 114 pairs cannot show
it.

![The frozen undercut window at the common lap (final model, 2018 to 2024 refit, other features at training medians). Shading marks where the chance of keeping the place is above 50%, between 25% and 50%, and below 25%, and blends from one zone to the next across each crossing's 95% bootstrap range (black bars, 1,000 refits). Open triangles show the same crossings from the 2018 to 2023 fit, so adding 2024 moved the window by at most about 0.2 s; grey diamonds show the 2018 to 2023 crossings averaged over real pairs.](figures/window_zones.png)
