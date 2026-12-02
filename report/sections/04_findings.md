# Findings

## The undercut window

::: {custom-style="Takeaway"}
**In plain terms.** From 1 s behind, an undercut is close to a coin flip. From 3 s behind the model gives it 13% when the rival answers a lap later and 22% when the rival waits longer. A chaser that has been faster in the laps before the stop, or that has other cars between it and the rival, has a wider window.
:::

![The undercut window, 2018 to 2023 training races. Left: the chance of keeping the place at each starting gap, for a rival who answers one lap later and one who waits two or three laps; the shaded bands show how far the curve moves when the analysis is repeated on resampled races. Middle: what happened to the comparison groups (both cars stopping on the same lap, or the leader stopping first). Right: how often the rival did not answer. Technical note: final model, common-lap outcome, other features at their training medians (no car between the two drivers, equal tyre ages, median recent pace and track temperature); bands are pointwise 95% intervals from 1,000 whole-race bootstrap refits.](../R/output/figures/undercut_window.png)

**How to read the curve.** Pick the gap on the bottom axis and read up to the curve for
the response you expect. The chance falls steeply in the first two seconds and
flattens after three. A rival who waits longer lifts the whole curve, because the
chaser's fresh tyres have more laps to gain time.

For a plain pair (no car between the two, equal tyre ages, median recent pace and
track temperature) the final model gives these chances, with 95% bootstrap ranges in
brackets:^[`R/output/training_runs/common_h3/window_point.csv` and `window_grid.csv`.]

| Starting gap | Rival waits 1 lap | Rival waits 2–3 laps |
| --- | --- | --- |
| 0.5 s | 60% (37–86%) | 70% (48–90%) |
| 1.0 s | 46% (29–70%) | 57% (39–79%) |
| 2.0 s | 23% (13–37%) | 34% (19–54%) |
| 3.0 s | 13% (6–21%) | 22% (12–37%) |
| 5.0 s | 5% (2–12%) | 12% (5–23%) |

Table: Chance of keeping the place for a plain pair.

**Where the window closes.** For a one-lap response the chance falls below 50% at a
gap of 0.85 s and below 25% at 1.87 s. If the rival waits two or three laps, these
points move out to 1.28 s and 2.63 s. For this pair, a one-lap undercut from more
than about 3 s behind has a chance below 15%. The ranges are wide: the one-lap 25%
point could plausibly sit anywhere from 1.21 to 2.64 s (Appendix A.3).

**For a typical pair the window is wider.** Two thirds of training pairs that start 4
to 6 s apart have at least one car between them, and a car between raises the
chance (section 4.2). Averaged over the real 2018 to 2023 pairs, with only the gap
changed, the chance falls below 50% at 0.91 s and below 25% at 2.08 s for a one-lap
response, and at 1.43 s and 3.29 s for two or three laps. At a 3 s gap the averaged
chance is 16% for a one-lap response and 27% for two or three
laps.^[`R/output/sensitivity/averaged_crossings.csv`.] We keep the plain-pair
curve as the reference, because the frozen model and the locked test were defined on
it. The averaged curve is the better guide to an average undercut.

## What moves the window

::: {custom-style="Takeaway"}
**In plain terms.** Recent pace, cars between the two drivers and the rival's delay each move the closing point by between a third and three quarters of a second. A slow stop can close the window altogether. The other features make little difference that these data can confirm.
:::

The clearest way to show a feature's effect is to say where the window closes when
that feature changes and everything else stays the same. Starting from the plain pair
and a one-lap response:^[`analysis/sensitivity/output/condition_shifts.csv`, common
lap, training seasons.]

| Situation | Chance falls below 25% at | Evidence |
| -------------------------------------------------- | ------------------ | -------------- |
| Plain pair (the reference) | 1.87 s | |
| Chaser 0.5 s a lap slower than the rival over the last three laps | 1.31 s | clear (z = −3.8) |
| Chaser 0.5 s a lap faster | 2.57 s | clear |
| One car between the two drivers | 2.20 s | clear (z = 2.7) |
| Two cars between | 2.61 s | clear |
| Rival waits two or three laps instead | 2.63 s | clear |
| Older tyres, hotter track or more traffic at the rejoin | about 0.3 s each | not confirmed |
| Circuit pit-lane time or overtaking difficulty | under 0.05 s | no visible effect |

Table: Where the window closes as the situation changes (one-lap response unless stated).

For tyre-age difference, track temperature and projected traffic the shifts are of a
plausible size for realistic changes (5 laps, 10 °C, one car), but each coefficient is
within 1.5 standard errors of zero, so the data cannot confirm them.

**A slow stop.** In an extension that adds the first stopper's pit-lane time over the
race median, each extra second lowers the chance noticeably. At a 1 s gap, a one-lap
undercut stays above a one-in-four chance only if the stop costs less than 2.8 s more
than usual. At 1.5 s the margin is 1.2 s, and from 2 s behind there is none. A rival
who waits two or three laps leaves more room: 4.9 s at a 1 s gap and 2.0 s at 2 s.
The raw rates agree: when the rival waited two or three laps, the undercut held in
38% of cases with a normal stop and in 0 of 28 cases when the stop was more than 2 s
slow.^[Extension 1; Appendix A.5.]

**The view from the car ahead.** For the leader the lesson is to answer quickly.
Among clean training pairs the trailing car was ahead at the common lap in 21% of
one-lap undercuts, 25% when the leader waited two laps and 39% when it waited three,
against 16% when both stopped on the same lap and 13% to 16% when the leader stopped
first. The ordering holds when the groups are matched on season, gap and tyre-age
difference.^[Extension 2; Appendix A.5.]

**Tyre choice at the stop.** Chasers who fitted the middle compound did slightly
better than those on the hardest, but the difference is much smaller than its
uncertainty, so we draw no conclusion from it (Appendix A.5).

**Car and driver strength.** A study of race results from 2014 to 2021 put about 88%
of the variation in finishing order down to the car and the rest to the
driver.^[van Kesteren and Bergkamp (2023), *Journal of Quantitative Analysis in
Sports* 19(4), 273–293; finishers only, rank-ordered logit model.] An undercut is a
narrower contest. The two cars are already within 6 s of each other on track, and
their cars are closer than two teams picked at random: over the previous five races
their race pace differed by a median of 0.40%, against 0.90% for any two teams in the
same race.^[`R/output/extensions/car_driver/context.csv`.] We measured each car by
its team's race pace over its previous five races and each driver against their own
teammate, using only races run before the one in question (extension 8).

The car still shows. When the chaser's car had been more than 0.3% faster (about 0.3 s
a lap), 34% of undercuts held, against 22% for evenly matched cars and 15% when the
chaser's car was the slower one. Added to the final model, a car 0.5% faster moves
the point where a one-lap undercut falls below one in four from 1.83 s to 2.12 s, and a
car 0.5% slower moves it to 1.57 s. The gain in forecasting a season the model has
not seen is small, though, and within the noise, because the lap times of the race
itself already carry much of the same information. The driver, measured against the
teammate, adds nothing we can detect once the car is known.^[Extension 8;
Appendix A.5.]

![Car strength and the undercut, training races 2018 to 2023, judged at the common lap and the three laps after it. Left: observed share of undercuts that held, by how the chaser's car compared with the rival's over the previous five races, with 95% Wilson intervals. Right: the final model plus the car's race-pace gap, at the training medians, when the rival answers after one lap. Model-based, not tested on held-out seasons.](../R/output/figures/car_driver.png)

## Do the results make sense?

::: {custom-style="Takeaway"}
**In plain terms.** The window behaves the way a strategist would expect: it narrows as the gap grows, it widens when the rival waits, and the raw race outcomes line up with the model. The one feature that points the "wrong" way, track temperature, is weak and we do not interpret it.
:::

A model can score well and still say something silly. We checked the window against
what a strategist would expect and against the raw outcomes.

- **The chance falls as the gap grows.** Every curve falls steadily with the gap, for
  both delays, as it should: a bigger gap needs a bigger tyre advantage to overturn.
- **The raw outcomes agree with the curve.** Without any model, one-lap undercuts
  kept the place in 56% of pairs that started within 1 s, 31% at 1 to 2 s, 24% at 2
  to 3 s and 7% to 12% beyond 3 s.^[`figures/training/observed_by_gap.csv`,
  descriptive.] These raw rates fall the same way as the curve.
- **Waiting is costly for the rival.** The longer the rival waits, the more laps the
  chaser's fresh tyres have to gain time, so the window should widen with the delay,
  and it does. Among the pairs the leader conceded at the common lap more often when
  it waited three laps than two (39% against 25%).
- **An undercut beats the alternatives.** Stopping first should be better than stopping
  on the same lap or second. At a 1 to 2 s gap, same-lap stops kept the place in 18%
  of cases and stops where the rival went first in 19%, against 31% for one-lap
  undercuts, and undercuts did better in every gap band up to 3 s.
- **A faster chaser does better.** A chaser that has been slower than the rival over
  the last three laps has a narrower window, and a faster one a wider window.
- **Cars between help.** This one is less obvious. A plausible reason is that a chaser
  sitting behind other cars has been losing time in their dirty air, and pitting
  releases it into clear track, so its fresh tyres gain more. The data show the
  pattern; they cannot prove the reason.
- **One result runs against intuition.** A hotter track went with a slightly lower
  chance, the opposite of the usual tyre warm-up story. Its standard error is close
  to its size, so we treat it as a weak predictive term, not an effect.
- **Three laps is the right horizon.** About one immediate gain in seven is lost
  within three laps (108 of 126 held), and almost nothing changes after that (94 of
  97 still ahead at five laps). Judging success at the out-lap alone would place the
  window about 0.3 s too far out; judging it at five laps would barely move it.
- **The method reproduces what happened.** The pipeline rebuilt all 354 battles in
  the original data export, and replaying the training seasons through the simulator
  put the observed rate inside the middle 90% of simulated seasons in all 12
  delay-and-gap bands (an in-sample check, not a test).
- **Extreme predictions need care.** The two most confident predictions on the
  held-out seasons both failed (81% in 2025 and 97.8% in 2026). The 2026 one had a
  tyre-age difference far outside anything in training (section 5).

## How it held up on new seasons

::: {custom-style="Takeaway"}
**In plain terms.** On a season the model had never seen, the extra features may have helped a little, but one season of races is too few to prove it. Both models also expected undercuts to work somewhat more often than they did in 2025, and that difference could be chance.
:::

The test for a strategist is simple: on races the model never saw, does it forecast
better than the gap-only curve, and does it get the overall success rate right?

| Season | Role | Pairs (races) | Predicted | Observed | Final minus gap-only log loss (95% interval) |
| -------- | ------------------ | ---------- | ----------- | ----------- | ---------------------- |
| 2024 | Used to choose the model | 139 (18) | about 23% | 23% | −0.059 (optimistic) |
| 2025 | Locked test, run once | 114 (19) | 23.4% | 16.7% | −0.028 (−0.078 to +0.020) |
| 2026 | New rules, description only | 44 (12) | 17.4% | 15.9% | −0.019 (−0.148 to +0.224) |

Table: Held-out seasons, three-lap outcome. Predicted is the final model's mean prediction; a negative difference favours the final model.

**The extra features were not clearly better on 2025.** The final model's log loss
was 0.028 lower than the gap-only curve's, but the interval runs from −0.078 to
+0.020 and includes zero. Brier scores were essentially equal. That gain is about the
size the training seasons predicted (0.025, from leaving one season out at a time), and
with 114 pairs from 19 races a test this size could not have confirmed a gain that
small. The 2024 gain is larger because 2024 was used to choose the model, so it is
optimistic.

**Both models predicted more successes than 2025 delivered.** Of 114 pairs, 19 kept
the place (16.7%, 95% interval 10.9% to 24.6%). Both mean predictions, 23.4% for the
final model and 22.6% for the gap-only curve, sit inside that interval, so the
over-prediction is suggestive, not established. In 2026, 7 of 44 pairs kept the place
(15.9%), and both models sit inside its interval too.

![Mean predicted success rate against the observed rate in each held-out season, three-lap outcome. In 2024 both models matched the observed 23%; in 2025 undercuts worked less often (16.7%, 95% interval 11% to 25%) than both models predicted (about 23%), a gap the sample cannot establish; in 2026 the final model predicts 17.4% and the gap-only curve 22.5% against an observed 15.9%, and both sit inside the observed share's 95% interval (8% to 29%).](../R/output/figures/predicted_vs_observed.png)

**What this means for a strategist.** The starting gap and the expected response
carry most of the information. Recent pace and cars between move the window in a
sensible way, but they add only a little forecasting skill on a new season. If
anything, undercuts worked less often in 2025 than the model expected, so there is no
case for reading the window more optimistically than it is. Appendix A.4 has the
full scores and the calibration by probability band.

## A guide for the pit wall

The guide uses the frozen model, the version fitted on 2018 to 2024 and tested on
2025, judged at the common lap so that both responses are compared at the same
point.^[`evaluation/locked_results/test/crossings.csv`.]

![The frozen undercut window: the chance of keeping the place, with the zones above 50%, between 25% and 50%, and below 25%. Each zone fades into the next across the range where its boundary could plausibly sit (black bars). Technical note: final model refitted on 2018 to 2024, common-lap outcome, other features at training medians; ranges are 95% intervals from 1,000 bootstrap refits. Open triangles show the same boundaries from the 2018 to 2023 fit, so adding 2024 moved the window by at most about 0.2 s; grey diamonds show the 2018 to 2023 boundaries averaged over real pairs.](../R/output/figures/window_zones.png)

::: {custom-style="Takeaway"}
**Reading the window on the pit wall.** For a plain pair:

- *Better than even:* under 1.05 s behind if the rival is expected to answer next lap, under 1.24 s if it is expected to wait two or three laps.
- *One in four to even:* 1.05 to 2.01 s for a next-lap answer, 1.24 to 2.75 s for a slower one.
- *Under one in four:* beyond 2.01 s for a next-lap answer, beyond 2.75 s for a slower one.

Faster recent pace or cars between the two move the boundaries out, and slower pace moves them in; the table in section 4.2 gives the sizes. For a next-lap answer, a stop 1.2 s slower than usual is enough to drop a 1.5 s undercut below one in four, and from 2 s behind any time lost at the stop does. Remember that the rival may not answer at all, which happened in 56% of comparable stops. These are rates from past undercuts that teams chose to try, not guarantees.
:::

## What the window means over many races (simulation)

A Monte Carlo simulator plays out thousands of pit cycles from the fitted window, to
show what a given chance looks like over a season. It is an assumption-based
illustration: it assumes the fitted model is the true process, so it adds no evidence
for the window.^[`R/11_simulate.R`; details and assumptions in Appendix A.5.] With
a normal stop, a 3 s gap gives 17% for a one-lap response and 31% for two or three
laps, a little above the averaged window because the simulation also averages over
the model's uncertainty and draws race situations from all training pairs.

![Five hundred simulated pit cycles at a 1 s gap (top) and a 3 s gap (bottom), with the rival staying out one lap longer and a normal stop; both rows use the same random draws. Each dot is one cycle: blue if the undercut held from the common lap through three more laps, orange if the rival kept the place. The bars show how the predicted chance spreads across the cycles, from the training race situation drawn, the race effect and the uncertainty in the coefficients. At 1 s the call is close to a coin flip (262 of 500 held; 52% in the 4,000-cycle grid), and the middle 90% of cycles have a predicted chance between 11% and 91%. At 3 s, 99 of 500 held (20%; 17% in the 4,000-cycle grid). Illustration of the fitted window (final model plus stop time, 2018 to 2023), not evidence for it.](../R/output/figures/report_monte_carlo_500.png)

The picture a strategist should take from it: even a coin-flip call fails half the
time, and a season of undercuts from 3 s behind produces mostly failures with the
occasional success. Judging a strategy by one result is judging it by luck.
