# Findings

## The undercut window

![The undercut window in the 2018 to 2023 training races, for a plain pair, judged at the common lap. Left: the chance of keeping the place at each gap for a rival who answers one lap later and one who waits two or three laps, with 95% bootstrap bands from 1,000 refits on resampled races. Middle: what happened when both cars stopped on the same lap or the leader stopped first. Right: how often the rival did not answer.](../R/output/figures/undercut_window.png)

The chance falls steeply over the first two seconds of gap and levels off after
three. A rival who waits longer lifts the whole curve, because the chaser's fresh
tyres have more laps to gain time.

| Starting gap | Rival waits 1 lap | Rival waits 2 or 3 laps |
| --- | --- | --- |
| 0.5 s | 60% (37 to 86%) | 70% (48 to 90%) |
| 1.0 s | 46% (29 to 70%) | 57% (39 to 79%) |
| 2.0 s | 23% (13 to 37%) | 34% (19 to 54%) |
| 3.0 s | 13% (6 to 21%) | 22% (12 to 37%) |
| 5.0 s | 5% (2 to 12%) | 12% (5 to 23%) |

Table: Chance of keeping the place for a plain pair, with 95% bootstrap intervals.

For a one-lap response, the chance falls below 50% at a gap of 0.85 s and below 25% at
1.87 s. If the rival waits two or three laps, these points move out to 1.28 s and
2.63 s. The intervals are wide: the one-lap 25% point could sit anywhere from 1.21 to
2.64 s. For a typical pair the window is wider than for the plain pair, because many
real pairs have cars between them. Averaged over the real training pairs, the 25%
point is 2.08 s for a one-lap response and 3.29 s for two or three laps.

## What moves the window

Starting from the plain pair with a one-lap response, the table shows where the chance
falls below 25% when one thing changes.

| Situation | Chance falls below 25% at | Evidence |
| -------------------------------------------------- | ------------------ | -------------- |
| Plain pair (reference) | 1.87 s | |
| Chaser 0.5 s a lap slower over the last three laps | 1.31 s | clear |
| Chaser 0.5 s a lap faster | 2.57 s | clear |
| One car between the two drivers | 2.20 s | clear |
| Two cars between | 2.61 s | clear |
| Rival waits two or three laps instead | 2.63 s | clear |
| Older tyres, hotter track or more traffic at the rejoin | about 0.3 s each | not confirmed |
| Circuit pit-lane time or overtaking difficulty | under 0.05 s | no visible effect |

Table: Where the window closes as the situation changes. "Clear" means the estimate is more than about two standard errors from zero.

**Extensions.** Several extensions, all on the training seasons, add detail:

- *A slow stop.* At a 1 s gap, a one-lap undercut keeps better than a one-in-four
  chance only if the stop costs less than 2.8 s more than usual. From 2 s behind there
  is no margin. When the rival waited two or three laps, the undercut held in 38% of
  cases with a normal stop and in 0 of 28 when the stop was more than 2 s slow.
- *The car ahead.* The car behind was ahead at the common lap in 21% of one-lap
  undercuts, 25% when the leader waited two laps and 39% when it waited three. The
  lesson for the leader is to answer quickly.
- *Tyre choice.* The compound fitted at the stop made no difference we could detect.
- *Car and driver strength.* A study of 2014 to 2021 results attributed about 88% of
  the variation in finishing order to the car.^[van Kesteren and Bergkamp (2023),
  *Journal of Quantitative Analysis in Sports* 19(4), 273 to 293.] Undercut pairs
  already have similar cars, but the car still shows: when the chaser's car had been
  more than 0.3% faster over the previous five races, 33% of undercuts held, against
  21% for evenly matched cars and 16% when it was slower. Adding car pace to the model
  improves forecasts only within the noise, and the driver adds little once the car
  is known.

## Do the results make sense?

The window behaves as a strategist would expect. The chance falls as the gap grows,
and the raw rates follow the curve: one-lap undercuts kept the place in 56% of pairs
within 1 s, 31% at 1 to 2 s, 24% at 2 to 3 s and 7% to 12% beyond 3 s. Undercuts had a
higher observed success rate than same-lap stops or stopping second in every gap range
up to 3 s, though teams chose which of these to do. A faster
chaser does better, and a longer wait by the rival helps the chaser. Three laps is a
sensible horizon: 108 of 126 immediate gains held for three laps, and 94 of 97 were
still ahead at five. One result runs against intuition: a hotter track went with a
slightly lower chance, but the estimate is weak and we do not interpret it.

## Testing on new seasons

| Season | Role | Pairs (races) | Predicted | Observed | Log loss, final minus gap-only (95% interval) |
| -------- | ------------------ | ---------- | ----------- | ----------- | ---------------------- |
| 2024 | Used to choose the model | 139 (18) | about 23% | 23% | -0.059 (optimistic) |
| 2025 | Locked test, run once | 114 (19) | 23.4% | 16.7% | -0.028 (-0.078 to +0.020) |
| 2026 | Description only | 44 (12) | 17.4% | 15.9% | -0.019 (-0.148 to +0.224) |

Table: Held-out seasons, three-lap outcome. A negative difference favours the final model.

On 2025, the final model's log loss was 0.028 lower than the gap-only curve's, but the
interval includes zero, so the extra features were not clearly better. This gain is
close to what leaving out one training season at a time predicted (0.025), and 114
pairs from 19 races are too few to confirm a gain that small. Both models predicted
more successes than 2025 delivered (23.4% and 22.6% against 16.7%), but the observed
rate's 95% interval (10.9% to 24.6%) contains both predictions, so this is suggestive
only. That interval treats pairs as independent; pairs in the same race are related,
so an interval that allowed for races would be wider still. An earlier prototype had
looked at some 2025 results before the model was frozen. It used a different model and
none of its numbers are used here, but the 2025 test is not completely untouched. In 2026, 7 of 44 pairs kept the place (15.9%).

![Average predicted success rate against the observed rate in each held-out season, with the 95% interval of the observed share.](../R/output/figures/predicted_vs_observed.png)

## A guide for the pit wall

![The frozen window (final model fitted on 2018 to 2024, common lap, plain pair), with zones above 50%, between 25% and 50%, and below 25%. Black bars show the 95% range of each boundary from 1,000 bootstrap refits.](../R/output/figures/window_zones.png)

For a plain pair, using the frozen model:

- *Better than even:* less than 1.05 s behind if the rival is expected to answer the
  next lap, and less than 1.24 s if it is expected to wait two or three laps.
- *One in four to even:* 1.05 to 2.01 s for a next-lap answer, and 1.24 to 2.75 s for
  a slower one.
- *Less than one in four:* beyond 2.01 s for a next-lap answer, and beyond 2.75 s for
  a slower one.

Faster recent pace or cars between the two move these boundaries out, and a slow stop
moves them in. The rival may also not answer at all.

## What the window means over many races

A simulation that plays out thousands of pit cycles from the fitted model shows what
these chances mean in practice. It assumes the model is correct, so it illustrates
the window rather than adding evidence for it. At a 1 s gap, 262 of 500 simulated
undercuts held; at 3 s, 99 of 500 held. Even a coin-flip decision fails half the time,
so a strategy should not be judged by a single result.

![Five hundred simulated pit cycles at a 1 s gap (top) and a 3 s gap (bottom), rival waiting one lap, normal stop. Blue dots held and orange dots did not. Illustration only.](../R/output/figures/report_monte_carlo_500.png)
