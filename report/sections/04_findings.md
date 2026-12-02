# Findings

## The undercut window

::: {custom-style="Takeaway"}
**In brief.** From 1 s behind, an undercut is close to a coin flip. From 3 s behind, the model gives it 13% when the rival answers a lap later and 22% when the rival waits longer. A chaser that has been faster in the laps before the stop, or that has other cars between it and the rival, has a wider window.
:::

![The undercut window in the 2018 to 2023 training races. Left: the chance of keeping the place at each starting gap, for a rival who answers one lap later and for one who waits two or three laps. The shaded bands show how far the curve moves when the analysis is repeated on resampled races (95% intervals from 1,000 bootstrap refits). Middle: what happened in the comparison groups, where both cars stopped on the same lap or the leader stopped first. Right: how often the rival did not answer. The curves use the final model, judged at the common lap, for a plain pair (no car between the two drivers, equal tyre ages, and median recent pace and track temperature).](../R/output/figures/undercut_window.png)

**How to read the curve.** Find the gap on the bottom axis and read up to the curve
for the response you expect. The chance falls steeply over the first two seconds and
levels off after three. A rival who waits longer lifts the whole curve, because the
chaser's fresh tyres have more laps in which to gain time.

For a plain pair, the final model gives the chances below. The ranges in brackets are
95% bootstrap intervals.

| Starting gap | Rival waits 1 lap | Rival waits 2 or 3 laps |
| --- | --- | --- |
| 0.5 s | 60% (37 to 86%) | 70% (48 to 90%) |
| 1.0 s | 46% (29 to 70%) | 57% (39 to 79%) |
| 2.0 s | 23% (13 to 37%) | 34% (19 to 54%) |
| 3.0 s | 13% (6 to 21%) | 22% (12 to 37%) |
| 5.0 s | 5% (2 to 12%) | 12% (5 to 23%) |

Table: Chance of keeping the place for a plain pair.

**Where the window closes.** When the rival answers after one lap, the chance falls
below 50% at a gap of 0.85 s and below 25% at 1.87 s. If the rival waits two or three
laps, these points move out to 1.28 s and 2.63 s. For this pair, a one-lap undercut
from more than about 3 s behind has a chance below 15%. The ranges are wide: the
one-lap 25% point could plausibly sit anywhere from 1.21 to 2.64 s (Appendix A.3).

**For a typical pair the window is wider.** Two thirds of training pairs that start 4
to 6 s apart have at least one car between them, and a car between the two raises the
chance (section 4.2). We therefore also averaged the model over the real 2018 to 2023
pairs, changing only the gap. On this average, the chance falls below 50% at 0.91 s and
below 25% at 2.08 s for a one-lap response, and at 1.43 s and 3.29 s for two or three
laps. At a 3 s gap, the averaged chance is 16% for a one-lap response and 27% for two
or three laps. We keep the plain-pair curve as the reference, because the frozen model
and the locked test were defined on it. The averaged curve is the better guide to an
average undercut.

## What moves the window

::: {custom-style="Takeaway"}
**In brief.** Recent pace, cars between the two drivers and the rival's delay each move the closing point by between a third and three quarters of a second. A slow stop can close the window altogether. The other features make little difference that these data can confirm.
:::

The clearest way to show the effect of a feature is to say where the window closes
when that feature changes and everything else stays the same. The table below starts from the
plain pair with a one-lap response.

| Situation | Chance falls below 25% at | Evidence |
| -------------------------------------------------- | ------------------ | -------------- |
| Plain pair (the reference) | 1.87 s | |
| Chaser 0.5 s a lap slower than the rival over the last three laps | 1.31 s | clear |
| Chaser 0.5 s a lap faster | 2.57 s | clear |
| One car between the two drivers | 2.20 s | clear |
| Two cars between | 2.61 s | clear |
| Rival waits two or three laps instead | 2.63 s | clear |
| Older tyres, hotter track or more traffic at the rejoin | about 0.3 s each | not confirmed |
| Circuit pit-lane time or overtaking difficulty | under 0.05 s | no visible effect |

Table: Where the window closes as the situation changes (one-lap response unless stated). "Clear" means the estimate is more than about two standard errors from zero; Appendix A.3 gives the values.

For tyre-age difference, track temperature and projected traffic, the shifts are of a
believable size for realistic changes (5 laps of tyre age, 10 °C, one car). However,
each estimate is within 1.5 standard errors of zero, so the data cannot confirm them.

**A slow stop.** In an extension that adds how much longer the first car's stop took
than the race median, each extra second lowers the chance noticeably. At a 1 s gap, a
one-lap undercut keeps better than a one-in-four chance only if the stop costs less
than 2.8 s more than usual. At a 1.5 s gap the margin is 1.2 s, and from 2 s behind
there is no margin at all. A rival who waits two or three laps leaves more room: 4.9 s
at a 1 s gap and 2.0 s at a 2 s gap. The raw rates agree. When the rival waited two or
three laps, the undercut held in 38% of cases with a normal stop and in 0 of 28 cases
when the stop was more than 2 s slow (extension 1, Appendix A.5).

**The view from the car ahead.** For the leader, the lesson is to answer quickly. Among
clean training pairs, the car behind was ahead at the common lap in 21% of one-lap
undercuts, 25% when the leader waited two laps and 39% when it waited three. This
compares with 16% when both cars stopped on the same lap and 13% to 16% when the leader
stopped first. The order stays the same when the groups are matched on season, gap
and tyre-age difference (extension 2, Appendix A.5).

**Tyre choice at the stop.** Chasers who fitted the middle compound did slightly better
than those who fitted the hardest, but the difference is much smaller than its
uncertainty, so we draw no conclusion from it (Appendix A.5).

**Car and driver strength.** A study of race results from 2014 to 2021 attributed
about 88% of the variation in finishing order to the car and the rest to the
driver.^[van Kesteren and Bergkamp (2023), *Journal of Quantitative Analysis in
Sports* 19(4), 273 to 293. The study used finishers only and a rank-ordered logit
model.] An undercut is a narrower contest. The two cars are already within 6 s of each
other on track, and their cars are more evenly matched than two teams picked at
random. Over the previous five races, their race pace differed by a median of 0.36%,
against 0.88% for any two teams in the same race. We measured each car by its team's
race pace over its previous five races, and each driver against their own teammate,
using only races run before the one in question (extension 8).

The car still matters. When the chaser's car had been more than 0.3% faster (about
0.3 s a lap), 33% of undercuts held, against 21% for evenly matched cars and 16% when
the chaser's car was the slower one. Added to the final model, a car 0.5% faster moves
the point where a one-lap undercut falls below one in four from 1.83 s to 2.11 s, and
a car 0.5% slower moves it to 1.56 s. However, the gain in forecasting a season the
model has not seen is small and within the noise, because the lap times from the race
itself already carry much of the same information. Once the car is known, the driver
(measured against the teammate) adds little that we can detect (extension 8, Appendix
A.5).

![Car strength and the undercut, training races 2018 to 2023, judged at the common lap and the three laps after it. Left: the share of undercuts that held, by how the chaser's car compared with the rival's over the previous five races, with 95% Wilson intervals. Right: the final model with the car's race-pace gap added, at the training medians, when the rival answers after one lap. This result is model-based and was not tested on held-out seasons.](../R/output/figures/car_driver.png)

## Do the results make sense?

::: {custom-style="Takeaway"}
**In brief.** The window behaves the way a strategist would expect. It narrows as the gap grows, it widens when the rival waits, and the raw race outcomes match the model. The one feature that points the "wrong" way, track temperature, is weak, and we do not interpret it.
:::

A model can score well and still say something that makes no sense. We checked the
window against what a strategist would expect and against the raw outcomes.

- **The chance falls as the gap grows.** Every curve falls steadily with the gap, for
  both delays. This is expected: a bigger gap needs a bigger tyre advantage to
  overturn.
- **The raw outcomes agree with the curve.** Without any model, one-lap undercuts kept
  the place in 56% of pairs that started within 1 s, 31% at 1 to 2 s, 24% at 2 to 3 s,
  and 7% to 12% beyond 3 s. These raw rates fall in the same way as the curve.
- **Waiting is costly for the rival.** The longer the rival waits, the more laps the
  chaser's fresh tyres have to gain time, so the window should widen with the delay.
  It does. The leader lost the place at the common lap more often when it waited three
  laps than when it waited two (39% against 25%).
- **An undercut beats the alternatives.** Stopping first should be better than
  stopping on the same lap or second. At a 1 to 2 s gap, same-lap stops kept the place
  in 18% of cases and stops where the rival went first in 19%, against 31% for one-lap
  undercuts. Undercuts did better in every gap range up to 3 s.
- **A faster chaser does better.** A chaser that has been slower than the rival over
  the last three laps has a narrower window, and a faster one has a wider window.
- **Cars between the two help.** This result is less obvious. One possible reason is
  that a chaser sitting behind other cars has been losing time in their turbulent air,
  and pitting releases it into clear track, so its fresh tyres gain more. The data show
  the pattern but cannot prove the reason.
- **One result runs against intuition.** A hotter track went with a slightly lower
  chance, the opposite of what the usual tyre warm-up explanation suggests. Its
  standard error is close to its size, so we treat it as a weak predictive term, not
  as a real effect.
- **Three laps is the right horizon.** About one in seven immediate gains is lost
  within three laps (108 of 126 held), and almost nothing changes after that (94 of 97
  were still ahead at five laps). Judging success at the out-lap alone would place the
  window about 0.3 s too far out. Judging it at five laps would barely move it.
- **The method reproduces what happened.** The pipeline rebuilt all 354 battles in the
  original data export. Replaying the training seasons through the simulator put the
  observed rate inside the middle 90% of simulated seasons in all 12 delay and gap
  groups. This is a check on the training data, not a test.
- **Extreme predictions need care.** The two most confident predictions on the
  held-out seasons both failed (81% in 2025 and 97.8% in 2026). The 2026 one had a
  tyre-age difference far outside anything seen in training (section 5).

## How it held up on new seasons

::: {custom-style="Takeaway"}
**In brief.** On a season the model had never seen, the extra features may have helped a little, but one season of races is too few to prove it. Both models also expected undercuts to work somewhat more often than they did in 2025, and that difference could be chance.
:::

The test is simple. On races the model never saw, does it forecast better than the
gap-only curve, and does it get the overall success rate right?

| Season | Role | Pairs (races) | Predicted | Observed | Log loss, final model minus gap-only (95% interval) |
| -------- | ------------------ | ---------- | ----------- | ----------- | ---------------------- |
| 2024 | Used to choose the model | 139 (18) | about 23% | 23% | -0.059 (optimistic) |
| 2025 | Locked test, run once | 114 (19) | 23.4% | 16.7% | -0.028 (-0.078 to +0.020) |
| 2026 | New rules, description only | 44 (12) | 17.4% | 15.9% | -0.019 (-0.148 to +0.224) |

Table: Held-out seasons, three-lap outcome. "Predicted" is the final model's average prediction. A negative difference favours the final model.

**The extra features were not clearly better on 2025.** The final model's log loss was
0.028 lower than the gap-only curve's, but the interval runs from 0.078 lower to 0.020
higher, so it includes zero. The Brier scores were almost equal. This gain is about
the size that the training seasons predicted (0.025, from leaving out one season at a
time), and a test with 114 pairs from 19 races could not have confirmed a gain that
small. The 2024 gain is larger because 2024 was used to choose the model, so it is
optimistic.

**Both models predicted more successes than 2025 delivered.** Of 114 pairs, 19 kept the
place (16.7%, with a 95% interval of 10.9% to 24.6%). Both average predictions, 23.4%
for the final model and 22.6% for the gap-only curve, sit inside that interval. The
over-prediction is therefore suggestive, not established. In 2026, 7 of 44 pairs kept
the place (15.9%), and both models also sit inside its interval.

![Average predicted success rate against the observed rate in each held-out season, three-lap outcome. In 2024, both models matched the observed 23%. In 2025, undercuts worked less often (16.7%, 95% interval 11% to 25%) than both models predicted (about 23%), a difference the sample cannot confirm. In 2026, the final model predicts 17.4% and the gap-only curve 22.5%, against an observed 15.9%. Both sit inside the 95% interval of the observed share (8% to 29%).](../R/output/figures/predicted_vs_observed.png)

**What this means for a strategist.** The starting gap and the expected response carry
most of the information. Recent pace and cars between the two move the window in a
sensible way, but they add only a little forecasting skill on a new season. If
anything, undercuts worked less often in 2025 than the model expected, so there is no
reason to read the window more optimistically than it is. Appendix A.4 has the full
scores and the calibration by probability range.

## A guide for the pit wall

This guide uses the frozen model, the version fitted on 2018 to 2024 and tested on
2025. It is judged at the common lap, so that both responses are compared at the same
point.

![The frozen undercut window, showing the chance of keeping the place and the zones above 50%, between 25% and 50%, and below 25%. Each zone fades into the next across the range where its boundary could plausibly sit (black bars). The model is the final model refitted on 2018 to 2024, with the common-lap outcome and other features at the training medians. Ranges are 95% intervals from 1,000 bootstrap refits. Open triangles show the same boundaries from the 2018 to 2023 fit, so adding 2024 moved the window by at most about 0.2 s. Grey diamonds show the 2018 to 2023 boundaries averaged over real pairs.](../R/output/figures/window_zones.png)

::: {custom-style="Takeaway"}
**Reading the window on the pit wall.** For a plain pair:

- *Better than even:* less than 1.05 s behind if the rival is expected to answer the next lap, and less than 1.24 s if it is expected to wait two or three laps.
- *One in four to even:* 1.05 to 2.01 s for a next-lap answer, and 1.24 to 2.75 s for a slower one.
- *Less than one in four:* beyond 2.01 s for a next-lap answer, and beyond 2.75 s for a slower one.

Faster recent pace or cars between the two move the boundaries out, and slower pace moves them in (the table in section 4.2 gives the sizes). For a next-lap answer, a stop 1.2 s slower than usual is enough to drop a 1.5 s undercut below one in four, and from 2 s behind any time lost at the stop does. Remember that the rival may not answer at all, which happened in 56% of comparable stops. These are rates from past undercuts that teams chose to try, not guarantees.
:::

## What the window means over many races (simulation)

A Monte Carlo simulator plays out thousands of pit cycles from the fitted window, to
show what a given chance looks like over a season. It is an illustration built on
assumptions: it assumes the fitted model is the true process, so it adds no new
evidence for the window (Appendix A.5). With a normal stop, a 3 s gap gives 17% for a
one-lap response and 31% for two or three laps. This is a little above the averaged
window, because the simulation also averages over the model's uncertainty and draws
race situations from all training pairs.

![Five hundred simulated pit cycles at a 1 s gap (top) and a 3 s gap (bottom), with the rival staying out one lap longer and a normal stop. Both rows use the same random draws. Each dot is one cycle: blue if the undercut held from the common lap through three more laps, and orange if the rival kept the place. The bars show how the predicted chance varies across cycles, because of the training race situation drawn, the race effect and the uncertainty in the coefficients. At 1 s, the decision is close to a coin flip (262 of 500 held; 52% in the 4,000-cycle grid), and the middle 90% of cycles have a predicted chance between 11% and 91%. At 3 s, 99 of 500 held (20%; 17% in the 4,000-cycle grid). This illustrates the fitted window (final model plus stop time, 2018 to 2023) and is not evidence for it.](../R/output/figures/report_monte_carlo_500.png)

The lesson for a strategist is that even a coin-flip decision fails half the time,
and a season of undercuts from 3 s behind produces mostly failures with an occasional
success. Judging a strategy by a single result means judging it by luck.
