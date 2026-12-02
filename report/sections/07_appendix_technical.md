```{=openxml}
<w:p><w:r><w:br w:type="page"/></w:r></w:p>
```

# Appendix A: Technical details {-}

This appendix gives the full technical account behind sections 2 to 5: exact definitions, the model specification and selection, every interval and sensitivity check, the held-out scores, the extensions, and the technical limitations. Footnotes name the committed file behind each number; Appendix B says how to rebuild them.

## A.1 Data, cohort and outcomes {-}

The source is the F1 Pit Wall snapshot of November 12, 2026: 213,132 driver laps from
193 Grands Prix (2018 to the 2026 race in Brazil) and 6,767 matched pit stops. Each lap
has its time, position, track status, compound, tyre age and weather. The raw files
are not in the repository, but their SHA-256 hashes are, and every derived table is
rebuilt from them by the pipeline. A rebuild on November 28 reproduced the three
derived tables byte for byte.^[Hashes: `data/raw_snapshot.sha256`. Pipeline:
`pipeline/build_pairs.py`, `pipeline/features.py` and `pipeline/candidates.py`.
Rebuilt tables: `pairs.csv`, `no_response.csv` and `tuning_candidates.csv`. Python
packages: `requirements.txt`. The R version, `R/01_pairs.R` and `R/02_features.R`,
rebuilds the same tables (Appendix B).]

A coverage audit, run before any model was fitted, rebuilt every pit-cycle pair from
the lap and stop tables and reproduced all 354 battles in the original export, which
checks the gap and stop logic.^[`analysis/coverage/`.] Seasons before 2018 were ruled
out: the public historical source has lap times and stops but no compounds, tyre age,
track status or rain, so clean windows cannot be built.

The seasons were split by race and fixed in advance (section 2).^[Decision D-003.]

**Pairs.** A pair is two drivers in the same race whose stops are at most three laps
apart, with no other stop by either driver in between. The *reference lap* is the lap
before the first stop, and every decision-time feature is measured at its end. The
car behind at that point is the *chaser* and the car ahead is the *leader*. The
*delay* is the leader's stop lap minus the chaser's. A delay of one to three laps is an
undercut, and the delay is how long the rival waited to respond. The pipeline finds
7,933 pairs.^[Definitions: `contracts/README.md` and `contracts/schema.csv`. Pairs:
`data/derived/pairs.csv`.]

**Core cohort.** The analysis uses pairs with a clean window (green and dry on every
lap, complete timing, dry compounds, no extra stop), drivers from different teams, a
delay of one to three laps, and a starting gap above 0 and up to 6.0 s. That leaves
**922 pairs in 151 races**; section 2 gives the counts by
season.^[`analysis/coverage/output/core_scope_races_by_split.csv`.]

Delays of two and three laps are pooled into one group, because 2025 has only 13
three-lap pairs. Pooling hides a gradient: in training, rivals who waited three laps
conceded the common lap more often than those who waited two (39% against 25%,
Appendix A.5). Teammate pairs (393 of 3,157 clean pairs) are excluded and used only as a
sensitivity check.

"Green" means track status 1 on every lap for both cars, so a local yellow flag
anywhere in the window excludes a pair, not only a safety car. Of the 1,558 pairs that
meet the other core conditions, 192 are excluded for local yellows alone, 217 for a
safety car, virtual safety car or red flag, 114 for a lap whose time was deleted for
track limits, 55 for rain, 47 for a non-dry compound and 11 for incomplete
laps.^[`analysis/sensitivity/output/exclusion_reasons_by_split.csv`, counts by split.]

**Outcomes.** The primary outcome, *sustained success*, means the chaser is ahead at
every lap boundary from the later of the two out-laps through three more laps. When
delays are compared, every pair is instead judged from the same *common lap*, the
chaser's stop lap plus four. A follow-up interrupted by a stop, a neutralisation,
rain, a retirement or missing timing counts as missing, never as a failure. In the
training core, 473 of the 564 pairs have a complete sustained outcome (91 missing),
and 108 of them succeed (22.8%); 449 have a complete common-lap outcome.^[Code names:
`success_h3` (sustained) and `success_common_h3` (common lap). Sources:
`evaluation/TRAINING_INTEGRATION.json` and `models/output/fit_summary.csv`.]

**No response.** When a chaser stops with a rival up to 10 s ahead who makes no stop
within three laps either side, the two are not a pair. This is a separate outcome,
with 6,798 records.^[`data/derived/no_response.csv`.] It is common. In 1,761 clean
training chaser stops (111 races) with a rival from another team up to 6 s ahead and
on the same stop cycle (the same number of earlier stops), the rival stopped on the
same lap in 9%, one lap later in 18%, two or three laps later in 17%, and not within
three laps in 56%. The no-response share is 62% if same-lap stops are left out, and
53% when only the nearest car ahead is counted. For rivals already on a later stop
cycle it is 93%, which is why those are kept out of the rate.^[Decision D-016.
`analysis/sensitivity/output/no_response_rate.csv`, training seasons only.]

**What the window estimates.** The window is a conditional probability. It is the
chance that the chaser keeps the place, given the gap and the decision-time features,
*if* the rival stops one lap later (or two to three laps later), the cycle stays green
and dry through the follow-up, and neither car stops again before the comparison lap.
None of these is known when the chaser pits. The rival's delay is part of the
scenario, not a feature,^[Its role in `contracts/schema.csv` is `cycle`.] and a longer
delay needs a longer clean stretch: four green laps for a one-lap delay, six for a
three-lap delay. The chance a pit wall actually faces at the moment of the call would
weight the one-lap curve, the two-to-three-lap curve and the no-response case by how
often each happens, and the shares above give those weights for the training races.

## A.2 Model specification and selection {-}

**Specification.** The window model is a logistic regression for sustained success
with a random intercept for each race, because pairs in one race share conditions and
stops. The starting gap enters as a natural cubic spline with three degrees of
freedom. The rival's delay enters as a shift for two-to-three-lap delays and a
delay-by-gap slope. The other decision-time terms are:

- tyre-age difference;
- the circuit's median pit-lane time;
- projected rejoin traffic: cars that would be within 2 s ahead after the stop,
  projected at the reference lap;^[Decision D-006.]
- cars between the two drivers;
- circuit overtaking difficulty.

The model is fitted by maximum likelihood with 25-node Gauss-Hermite quadrature over
the race intercept. Predictions are for a new race, so the intercept is integrated
out. The gap-only baseline is the same spline in a plain logistic
regression.^[`models/core.py`.]

**Selection on 2024.** Three candidate terms were tried: recent pace difference,
track temperature and a post-2022 era term. The rule for adding them was committed
before the code that scored 2024 and was not changed afterwards: a term enters if it
lowers both log loss and Brier score on 2024.^[Rule: `models/tune.py`.] On 139 core
2024 pairs with a complete outcome (18 races):^[`models/output/tuning/tune_metrics.csv`.]

| Model | Log loss | Brier |
| --- | --- | --- |
| Gap-only baseline | 0.470 | 0.150 |
| Primary model | 0.422 | 0.136 |
| + era | 0.426 | 0.139 |
| + recent pace difference | 0.415 | 0.132 |
| + track temperature | 0.417 | 0.133 |
| **+ pace + temperature (final model)** | **0.411** | **0.129** |

Table: Scores on the 2024 selection season (lower is better).

The primary model's gain over the baseline is clear: a log-loss difference of 0.048,
with a race-bootstrap 95% interval of 0.012 to
0.089.^[`R/output/tuning/tune_differences.csv`.] The further gains from pace and
temperature are inside the bootstrap noise, but they met the rule fixed in advance, so
the final model includes both.^[Model `final_v1`, decision D-010.] It has 13 fixed
effects plus the race SD, more than the proposal's limit of about ten for 108 training
successes. We report this as a limitation rather than change the rule after seeing
2024. Adding 68 training teammate pairs barely changes the fit (2024 log loss 0.421
against 0.422).^[`models/output/tuning/teammate_sensitivity.csv`.]

**Final model, fitted on 2018 to 2023.** Standardised coefficients, with standard
errors in brackets:^[`models/output/coefficients.csv`.]

- shift for a two-to-three-lap delay: 1.00 (0.31);
- tyre-age difference: -0.26 (0.16);
- cars between: 0.43 (0.14);
- recent pace difference: -0.57 (0.16), so a slower chaser has a lower chance;
- track temperature: -0.20 (0.15);
- pit-lane median, rejoin traffic and overtaking difficulty: each within one standard
  error of zero;
- race SD: 0.50.

Track temperature's sign (hotter track, lower chance) runs against the usual tyre
warm-up story, and its standard error is close to its size, so it is a predictive
term, not an effect. Section 4.2 and Appendix A.3 turn these coefficients into shifts of the window.

For the locked test, the final model was refitted on 2018 to 2024 and scored on 2025
once.^[`evaluation/LOCKED_TEST.md`.]

## A.3 The window in the training seasons {-}

Section 4.1 gives the chances for the plain pair. This section gives the intervals and checks behind them.

**Where the window closes.** For a one-lap delay the chance falls below 50% at a gap
of 0.85 s and below 25% at 1.87 s. If the rival waits two or three laps, these
crossings move out to 1.28 s and 2.63 s. For this pair, a one-lap undercut from more
than about 3 s behind has a chance below 15%. The bootstrap ranges are
wide:^[`R/output/training_runs/common_h3/crossing_intervals.csv`. The one-lap 50%
crossing was found in 908 of 1,000 refits.]

| Chance falls below | Rival waits 1 lap | Rival waits 2 or 3 laps |
| --- | --- | --- |
| 50% | 0.85 s (0.41 to 1.55) | 1.28 s (0.54 to 2.17) |
| 25% | 1.87 s (1.21 to 2.64) | 2.63 s (1.66 to 4.66) |

Table: Gaps at which the chance falls below 50% and 25%, plain pair, with 95% bootstrap ranges.

**For a typical pair the window is wider.** Two thirds of training pairs that start 4
to 6 s apart have at least one car between them (1.3 on average), and a car between
raises the chance (see below). Averaging the same fitted model over the real 2018 to
2023 pairs of each delay group, with only the gap changed, gives these
crossings:^[`R/output/sensitivity/averaged_crossings.csv` and
`averaged_window.csv`, 1,000 whole-race refits.]

| Chance falls below | Rival waits 1 lap | Rival waits 2 or 3 laps |
| --- | --- | --- |
| 50% | 0.91 s (0.39 to 1.42) | 1.43 s (0.73 to 2.04) |
| 25% | 2.08 s (1.52 to 2.62) | 3.29 s (2.29 to 4.90) |

Table: The same crossings averaged over the real training pairs.

At a 3 s gap the averaged chance is 16% (10% to 21%) for a one-lap delay and 27% (19%
to 37%) for two or three laps, instead of 13% and 22%. The plain-pair curve stays
the reference, because the frozen model and the locked test were defined on it. The
averaged curve is the better guide to an average undercut.

![The window for the plain pair (dashed) and averaged over the real 2018 to 2023 pairs of each delay group (solid, with its pointwise 95% bootstrap band). Final model, common-lap outcome, fitted on the training seasons.](../R/output/figures/averaged_window.png)

**What shifts the window.** Two decision-time features move it clearly (common lap,
other features as in the plain pair):^[`analysis/sensitivity/output/condition_shifts.csv`.]

- *Recent pace.* If the chaser has been 0.5 s a lap slower than the rival over the
  last three laps, the 25% crossing for a one-lap delay moves in from 1.87 s to 1.31 s.
  If it has been 0.5 s faster, the crossing moves out to 2.57 s (coefficient -0.61 per
  standard deviation, z = -3.8).
- *Cars between.* One car between the two drivers moves it out to 2.20 s, and two cars
  to 2.61 s (+0.39 per standard deviation, z = 2.7).

The rival's delay matters as much: 2.63 s for two or three laps. Tyre-age difference,
track temperature and projected rejoin traffic each shift the crossing by about 0.3 s
for plausible changes (5 laps, 10 °C, one car). But each of these coefficients is
within 1.5 standard errors of zero, so the data cannot confirm those shifts, and the
traffic projection barely tracks the traffic actually met (Appendix A.6). Circuit
pit-lane time and overtaking difficulty make no visible difference (under 0.05 s).

**The primary outcome gives almost the same window.** Judged from the pair's own
later out-lap rather than the common lap, the crossings barely move: 0.96 s (0.45 to
1.46 s) and 1.81 s (1.29 to 2.33 s) for a one-lap delay, and 1.34 s (0.60 to 2.08 s)
and 2.58 s (1.72 to 4.53 s) for two or three
laps.^[`R/output/training_runs/h3/crossing_intervals.csv`, 1,000 refits, none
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

| Outcome judged | Rival waits 1 lap | Rival waits 2 or 3 laps |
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

![The window for the plain pair for outcomes judged at the later out-lap (dotted), through three more laps (solid, the primary outcome) and through five (dashed), final model refitted on the same 434 training pairs.](../R/output/figures/horizon_window.png)

**Observed rates agree with the curve.** One-lap undercuts kept the place in 56% of
pairs that started within 1 s, 31% at 1 to 2 s, 24% at 2 to 3 s and 7% to 12% beyond
3 s. Same-lap stops (18% at 1 to 2 s) and stops where the rival went first (19% at 1
to 2 s) did worse than undercuts in every gap band up to
3 s.^[`figures/training/observed_by_gap.csv`, descriptive.] The right panel of the
window figure in section 4.1 shows rival no-response records as counts; Appendix A.1
gives the rate for rivals on the same stop cycle.

**How much the extra terms should help.** Leaving out one training season at a time
and predicting it from the other five gives an honest expectation for a new season.
Against the gap-only curve, the final model's log loss is 0.025 lower for the primary
outcome (difference -0.025, race-bootstrap 95% interval -0.057 to +0.006) and 0.014
lower at the common lap (-0.043 to +0.015). It is ahead in five of the six seasons on
the primary outcome. About a third of that gain comes from the delay terms (0.009),
half from recent pace and track temperature (0.012), and 0.004 from the circuit and
traffic terms.^[`R/output/sensitivity/season_cv.csv` and
`season_cv_by_season.csv`.] The out-of-bag check on the bootstrap refits points the
same way at the common lap (median log loss 0.496 against
0.500).^[`R/output/training_runs/common_h3/out_of_bag_intervals.csv`.]

## A.4 Held-out seasons {-}

**Model selection on 2024.** 2024 was used to choose the model, so its scores are optimistic. The final model's
2024 log loss is 0.059 lower than the gap-only baseline's, and its Brier score 0.021
lower,^[`models/output/tuning/tune_metrics.csv`.] more than twice the gain the
season-by-season check predicts for a new season.

**Locked test on 2025.** Both models were frozen after a refit on 2018 to 2024 and scored once on the 2025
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
loss is 0.028 lower for the primary outcome (race-bootstrap 95% interval -0.078 to
+0.020, 2,000 resamples) and 0.015 lower at the common lap (-0.071 to +0.033). Both
intervals include zero. Brier scores are essentially equal: the differences are
-0.002 (-0.021 to +0.018) and +0.002 (-0.019 to
+0.021).^[`evaluation/locked_results/test/metric_intervals.csv`.] With 114 pairs from
19 races, the test cannot separate the two models. The gain seen on 2024 points the
same way but is not confirmed. Its size is what the training seasons predicted: the
season-by-season check expected a gain of about 0.025 (0.014 at the common lap), and
2025 delivered 0.028 (0.015). With an interval half-width of about 0.05, a test of
this size could not have confirmed a gain that small.

![Held-out seasons at a glance: log loss of the final model minus the gap-only curve (left of zero favours the final model). 2025 and 2026 show 95% race-bootstrap intervals (2,000 resamples). 2024 is the season the final model was chosen on, with both models fitted on 2018 to 2023, so its point is optimistic and has no interval. The advantage shrinks after selection and every interval crosses zero.](../R/output/figures/heldout_scoreboard.png)

**Both models predicted more successes than 2025 delivered, but the sample cannot
establish it.** Of 114 pairs, 19 kept the place (16.7%, 95% Wilson interval 10.9% to
24.6%). Both mean predictions, 23.4% for the final model and 22.6% for the gap-only
curve, sit inside that interval. The final model expected about 26.7 successes
against 19 observed, z about -1.7 before allowing for pairs in the same race, so the
over-prediction is suggestive, not established. It is largest among the 23 pairs the
final model gave about 45% or more: they kept the place in 39% of cases against a
predicted 55%. In the lowest bin the final model predicted 8.5%, and 2 of 61 pairs
(3.3%) kept the place.^[`evaluation/locked_results/test/calibration.csv`.]

![Calibration on 2025 and 2026, three-lap outcome: mean predicted probability against the observed share in five bins, with the number of pairs in each bin and 95% Wilson intervals computed from the committed bin counts. Most bins are consistent with the diagonal. Most pairs sit in the lowest bin, where the final model's 8.5% against 3.3% in 2025 is small in points but a ratio of about 2.6; the bins above 40% hold one to sixteen pairs each.](../R/output/figures/calibration_2025_2026.png)

**The frozen window.** These crossings are read from the frozen curves, so they
describe the model fitted on 2018 to 2024, not a 2025 refit. At the common lap, as in
the training window above, the chance falls below 50% at 1.05 s and below 25% at
2.01 s for a one-lap delay, and at 1.24 s and 2.75 s for two or three laps. The
primary outcome gives 1.07, 1.89, 1.26 and 2.65 s.^[`evaluation/locked_results/test/crossings.csv`;
bootstrap ranges in `data/derived/frozen/crossing_intervals.csv`.] If the 2025
over-prediction is real, that season's window was narrower, but 114 pairs cannot show
it.

**2026 transfer (descriptive, extension 5).** We scored the 2026 season once, after the locked
test, with the unchanged 2018 to 2024 models and no
refit.^[`evaluation/locked_results/transfer/`; receipt
`evaluation/locked_receipts/transfer.json`.] Of 63 core pairs in 14 races, 44 pairs in
12 races have a three-lap outcome and 36 in 11 races have a common-lap one. The rest
are missing and are dropped, not counted as failures.

On the primary outcome the final model's log loss is 0.382 against 0.401 for the
gap-only curve, a difference of -0.019 (95% race-bootstrap interval -0.148 to
+0.224). Its Brier score is 0.114 against 0.127. At the common lap the log losses are
0.389 and 0.394 (difference -0.005, interval -0.133 to +0.214). The final model is
again slightly ahead and again not clearly better.

In 2026, 7 of 44 pairs kept the place (15.9%, 95% Wilson interval 7.9% to 29.4%). The
final model's mean prediction (17.4%) and the gap-only curve's (22.5%) both sit inside
that interval, so these data cannot tell the two models' calibration apart. At the
common lap the predictions are 18.4% and 23.2% against 6 of 36 (16.7%).

One pair moves the score. The final model gave it 97.8%, and it did not keep the
place.^[`evaluation/locked_results/transfer/calibration.csv`, bin 5.] That pair alone
adds 0.087 to the final model's log loss of 0.382, which is why the interval on the
difference is so wide. Its tyre-age difference was -33 laps (11 against 44), outside
the training range of -25 to +24.^[`analysis/sensitivity/output/feature_support.csv`
and `extreme_predictions.csv`, features only.]

Because nothing was refitted, the 2026 window is the frozen one in section 4.5. In 2026
the two- or three-lap pairs all have gaps of 1.6 s or more, so that group's 50%
crossing lies outside the gaps this season observed. With 11 or 12 races these numbers
describe one partial season under new rules. They are not a second test and cannot
show that the model transfers. Section 4.4 and this appendix show 2026 next to 2024 and 2025 in the
held-out comparison, rate and calibration figures.

## A.5 Extensions {-}

Each result is labelled *evaluated on held-out seasons*, *descriptive* or
*assumption-based*, as the proposal requires. All use the core definitions, the common
lap and the training seasons unless stated otherwise.

**1. Pit-stop time tolerance (assumption-based).** We added one term to the final
model (common-lap outcome): the first stopper's pit-lane time over the race median.
Each extra second lowers the log-odds by
0.40.^[`analysis/extensions/execution/output/run.json`.] At a 1 s gap, a one-lap
undercut stays above 25% only if the stop costs less than 2.8 s more than usual. At
1.5 s the margin is 1.2 s, and from 2 s there is none. A rival who waits two or three
laps leaves more room: 4.9 s at a 1 s gap and 2.0 s at
2 s.^[`analysis/extensions/execution/output/tolerance.csv`.] Observed training rates
fall the same way. Pairs where the rival waited two or three laps kept the place in
38% of cases with a normal stop, 28% with a stop 0 to 1 s slow, 15% at 1 to 2 s slow,
and 0 of 28 when the stop was more than 2 s
slow.^[`analysis/extensions/execution/output/observed_by_excess.csv`, descriptive.]
The model assumes the same slope at every gap and delay.

**2. The defender's view and the comparison group (descriptive).** Among clean,
different-team training pairs, the trailing car was ahead at the common lap in 21% of
one-lap undercuts, 25% at two laps and 39% at three. That compares with 16% when both
stopped on the same lap and 13% to 16% when the leader stopped
first.^[`analysis/extensions/defender/results/train/defender_rates.csv`, outcome
`success_common_h0`, with 95% race-bootstrap intervals.] This outcome is a single
moment, ahead at the common lap, not the three-lap outcome of the window. Seen from
the leader, a rival who answers within a lap concedes about half as often as one who
waits three laps.

The proposal also promised a comparison matched on season, one-second gap band and
tyre-age difference. On the sustained common-lap outcome, the matched rates
are:^[`analysis/extensions/defender/results/train/matched_overlap.csv`.]

| One-lap undercut against | Undercut kept the place | Other group | Shared strata | Matched pairs per group |
| --- | --- | --- | --- | --- |
| Rival waits 2 or 3 laps | 17% | 30% | 53 | 104 |
| Both stop on the same lap | 17% | 13% | 43 | 74 |
| Leader stops first | 20% | 10% | 69 | 126 |

Table: Matched comparison, sustained common-lap outcome.

Matching on what the data can match leaves the ordering unchanged: an undercut beats
stopping on the same lap or second, and a slower response helps it. These are
associations, since stops were chosen, not assigned.

**3. Tyre choice at the stop (model-based, training seasons).** Chasers who fitted the
event's middle compound did slightly better than those on the hardest: the
coefficient for the standardised middle-compound indicator is 0.12, with a standard
error of 0.18 (z = 0.7; 386 pairs in 82
races).^[`analysis/extensions/tyre_choice/output/coefficients.csv`.] A coefficient
this much smaller than its standard error is not evidence of a difference, so the
extension's crossings are illustrative only, and the compound is the team's
choice.^[`analysis/extensions/tyre_choice/output/crossings.csv`.] Softest-compound
stops (47 training pairs) are reported descriptively only.

**4. Safety car and VSC (descriptive).** Neutralised windows are rarely usable. Most
pairs with a safety car in the window have an interrupted follow-up, so their outcomes
are missing. Dry status is not verified for these rows. We report counts and timing
gains only and draw no window.^[`analysis/extensions/neutralisation/`, results in
`results/train/`.]

Smaller interruptions matter too. The core cohort excludes any cycle with a local
yellow flag (Appendix A.1), and those cycles behave differently. In training, 46% of the
133 yellow-only pairs (30 races) were ahead at the later out-lap, against 26% in the
core, and the difference holds in every gap band: 72% against 50% up to 2 s, 39%
against 22% at 2 to 4 s, and 29% against 14% at 4 to 6
s.^[`analysis/sensitivity/output/train_excluded_rates.csv`, descriptive.] A local
yellow during the cycle goes with nearly double the immediate success. These data
cannot say why, and the window does not cover these cycles.

**5. 2026 transfer (descriptive).** See Appendix A.4.

**6. Interactive view (descriptive).** An R Shiny app shows the window and the
observed tables for a chosen gap, delay and outcome. It reads only the shared data
tables, fits nothing at start-up, interpolates only inside the supported grid, and
filters to the training seasons before it converts any outcome. Run it with
`Rscript -e "shiny::runApp('demo', launch.browser=TRUE)"`.^[`demo/`. It reads the R
outputs `R/output/derived/pairs.csv` and `no_response.csv`, and the training window
with its bootstrap ranges in `R/output/app/window_grid.csv`.]

**7. Simulation and one-cycle replay (assumption-based).** A Monte Carlo simulator
turns the window into many simulated pit cycles.^[`R/11_simulate.R`, a translation of
`models/simulate.py`.] It refits the
final model on the 2018 to 2023 core pairs at the common lap, with one extra term: the
first stopper's pit-lane time over the race median (extension 1). It covers 528
scenarios (gap 0.25 to 6 s, both delay groups, a stop 0 to 5 s slower than usual) and
plays 4,000 pit cycles for each. Every cycle draws the coefficients from their
estimated uncertainty, a real training pit cycle for the other features, a race effect
and the outcome.^[`R/output/simulation/scenario_grid.csv`.]

With a normal stop, a 3 s gap gives 17% for a one-lap delay and 31% for two or three
laps. That is somewhat above the window averaged over real pairs (16% and 27%,
Appendix A.3), because the simulation also averages over the uncertainty in the
coefficients and draws the other features from all training pairs rather than from
those of the delay group. Replaying the training seasons through the simulator, with
their own gaps, delays and stop times, puts the observed rate inside the middle 90% of
simulated seasons in all 12 delay-and-gap bands. This is an in-sample check, not a
test.^[`R/output/simulation/season_check.csv`.]

The numbers rest on assumptions: the fitted model is the true process, the stop-time
slope is the same at every gap and delay, a slow stop changes nothing else, and the
other features do not depend on the gap. No 2024 to 2026 outcome is used. A
self-contained web page shows the simulated surface, runs the same simulation in the
browser and replays eight real training pit
cycles.^[`models/output/simulation/undercut_lab.html`.] The two figures in sections 2 and 4.6 are
print versions of its 500-race run and one of its replays; the replay uses the
recorded lap times, not the page's interpolated laps.^[`R/12_figures.R`. The web page
runs the Python simulator, whose 500-race counts differ from R's only by random draws.]
Because the simulator is built from the fitted window, they show what the window means
over many races and in one race; they add no evidence for it.

**8. Car and driver strength (model-based, training seasons).** Every measure uses only
races before the one predicted, from the 2018 to 2023 race results and lap
times, and enters a pair as chaser minus leader, so a negative value means the
chaser's side has been faster.^[`R/13_car_driver.R`, a translation of
`analysis/extensions/car_driver/`. Tables in `R/output/extensions/car_driver/`.]

- *Car race pace* (`car_pace5_era`, the headline measure): the team's better driver's
  median clean lap (green, accurate, not deleted, no pit lap, dry tyres, within 107%
  of that driver's race median, at least 10 laps) as a percentage slower than the
  race's fastest driver, averaged over the team's last five races. It carries over
  from the previous season and restarts at the 2022 rule change; a version that does
  not restart is reported beside it.
- *Car grid position* (`car_grid5`): the team's mean grid slot over its last five
  races. It stands in for qualifying, which the raw snapshot does not have, so grid
  penalties add noise.
- *Constructor standings* (`champ_rank`): rank on race points earlier in the season;
  in a season's first race, the previous season's final rank.
- *Driver against teammate* (`drv_tm_pace10`, `drv_tm_grid10`): the driver's median
  gap to the teammate over their last 10 races (at least 3), in clean-lap pace or grid
  slots. A good driver in a slow car shows up here and not in the car measures.

Each measure was added in turn to the final model and scored by leaving out one
training season at a time. Pooled log loss on the held-out seasons, minus the final
model's, with 95% whole-race bootstrap ranges of the paired
difference:^[`R/output/extensions/car_driver/cv_scores.csv`.]

| Added to the final model | 3-lap outcome (473 pairs) | Common lap (449 pairs) |
| --- | --- | --- |
| Car race pace, last 5 races | -0.005 (-0.014 to +0.005) | -0.010 (-0.028 to +0.007) |
| Car grid position, last 5 races | -0.004 (-0.012 to +0.004) | -0.005 (-0.015 to +0.004) |
| Constructor standings | -0.002 (-0.007 to +0.003) | -0.004 (-0.012 to +0.004) |
| Driver against teammate, pace | -0.001 (-0.011 to +0.007) | -0.001 (-0.008 to +0.008) |
| Driver against teammate, grid | 0.000 (-0.004 to +0.004) | 0.000 (-0.003 to +0.005) |
| Car pace and driver pace together | -0.007 (-0.021 to +0.006) | -0.010 (-0.031 to +0.009) |

Table: Season cross-validation of car and driver measures (negative is better).

Race-pace measures beat grid position and standings, and resetting at 2022 makes no
practical difference. Fitted on all training pairs, the car-pace coefficient is -0.35
per standard deviation (0.66%) at the common lap (z = -2.6) and -0.22 on the 3-lap
outcome (z = -1.6), and it lowers the estimated race-to-race SD from 0.61 to 0.43,
so part of what looked like a race effect was the car.^[`R/output/extensions/car_driver/coefficients.csv`.]
At the training medians, a car 0.5% faster moves the common-lap 25% point from 1.83 s
to 2.11 s for a one-lap response and from 2.65 s to 3.22 s for two or three laps; a
car 0.5% slower moves them to 1.56 s and 2.24 s.^[`R/output/extensions/car_driver/crossings.csv`.]
Observed common-lap rates were 33% (38 of 115, Wilson 25 to 42%) with the faster car,
21% (43 of 202) when matched and 16% (21 of 128, 11 to 24%) with the slower
one.^[`R/output/extensions/car_driver/observed_by_band.csv`.] For drivers the raw
rates are 28% when the chaser had beaten their own teammate by more than 0.2% and
about 20% otherwise, but the term barely improves forecasts, on its own or beside
the car.

These results are not tested on held-out seasons. The final model was frozen before
2025 and 2026 were scored, and both seasons are spent; 2024 already chose the final
model, so a second look there would be inflated by that choice. The final model is
unchanged. As with the other features, these are associations within the cycles
teams chose to run.

## A.6 Technical limitations {-}

- **Chosen, not assigned.** Every observed undercut was chosen by a team that expected
  it to work, and the rival chose its delay. Effects of gap and delay are associations
  within this cohort, not causal effects.
- **A conditional window.** The curve assumes the rival responds within three laps and
  the cycle stays green and dry through the follow-up (Appendix A.1). A rival on the same
  stop cycle did not respond within three laps in 56% of training chaser stops, so the
  window describes the subset of undercut attempts where it did.
- **Small held-out seasons.** 2024 has 139 scored pairs in 18 races and was used to
  choose the model. 2025 has 114 scored pairs in 19 races. Its observed 16.7% has a 95%
  Wilson interval of 10.9% to 24.6%, and the over-prediction (about 26.7 expected
  successes against 19, z about -1.7 before allowing for races) is suggestive, not
  established. The partial 2026 season has 44 scored pairs in 12 races (7.9% to
  29.4%). The 2025 log-loss interval has a half-width of about 0.05, so it could not
  have confirmed a gain of the size the training seasons predict (about 0.025,
  Appendix A.3).
- **Model size.** The final model has 13 fixed effects for 108 training successes,
  more than the proposal's target of about ten. Track temperature entered on a 2024
  gain inside the noise. Its sign (hotter track, lower chance; z = -1.3 in training)
  runs against the usual tyre warm-up story, so it is a predictive term, not an
  effect.
- **Lap-boundary outcomes.** Passes and re-passes within a lap are invisible.
- **Missing outcomes.** 152 core pairs lack a three-lap outcome (91 in training; 26,
  16 and 19 in 2024 to 2026). The main causes are laps deleted for track limits (56),
  safety cars, VSCs and red flags (37), and local yellows (35). Retirements (12),
  further stops (11) and rain (1) are
  rare.^[`analysis/sensitivity/output/missing_h3_by_split.csv`.] A deleted lap still
  has a valid line-crossing time, but the pipeline treats it as missing timing, which
  also keeps 114 otherwise eligible pairs out of the cohort. In training those pairs
  were ahead at the later out-lap about as often as core pairs (24% against 26%), so
  the rule costs precision rather than adding bias. It is the first rule we would
  change. Also, 73 of the 91 missing training outcomes belong to chasers already behind
  at the later out-lap, who have failed whatever happens next. Leaving all missing
  outcomes out gives a training success rate of 22.8%. A two-part estimate that uses
  those known failures gives 21.9%, and recoding them as failures gives
  19.8%.^[`analysis/sensitivity/output/train_missing_outcomes.csv`.] The effect is
  about one point, and the frozen results keep the rule fixed in advance.
- **Fully green cycles only.** A local yellow anywhere in the window excludes a pair
  (192 pairs), and in training those cycles had nearly double the immediate success
  (Appendix A.5). The window applies to fully green cycles, which is narrower than "no
  safety car".
- **Missing context.** Setup, fuel load and tyre temperature are not in the data.
  Recent pace is missing for about 3% of core pairs and is filled with the training
  median.
- **Projected traffic.** Rejoin traffic is projected at the reference lap from the
  circuit's full pit-lane median.^[Decision D-006.] On training core pairs the
  projection correlates 0.06 with the traffic actually met at the end of the out-lap,
  and no assumed pit loss 2 to 10 s shorter lifts that above
  0.18.^[`analysis/sensitivity/output/traffic_proxy.csv`.] The proxy does not track
  real traffic, so its near-zero coefficient says nothing about whether traffic
  matters.
- **Extrapolation.** Linear terms are not capped. The two most confident held-out
  predictions both failed: 81% in 2025 and 97.8% in 2026.^[Bin 5 of each season's
  `calibration.csv`.] The 2026 pair's tyre-age difference of -33 laps is 10.6 training
  standard deviations from the mean and outside the training range of -25 to
  +24.^[`analysis/sensitivity/output/feature_support.csv`.] Future work should clip
  features to the training range.
- **Holdout exposure.** An earlier prototype computed 2025 scores before the model
  freeze. It used a different model, and none of its numbers enter this
  report.^[Recorded in `DECISIONS.md`, decision D-011.]
