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
| One car between the two drivers | 2.20 s | not in the data (see 4.3) |
| Two cars between | 2.61 s | a step, not a trend (see 4.3) |
| Rival waits two or three laps instead | 2.63 s | clear |
| Older tyres, hotter track or more traffic at the rejoin | about 0.3 s each | not confirmed |
| Circuit pit-lane time or overtaking difficulty | under 0.05 s | no visible effect |

Table: Where the window closes as the situation changes. "Clear" means the estimate is more than about two standard errors from zero. The model moves the window by the same amount for every extra car between the two drivers; Section 4.3 shows the data do not.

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

## Which inputs hold up

Because the training sample is small (108 successes) and the final model has 13 fixed
effects, we checked on the training seasons alone where the model can be trusted. No
2024 to 2026 result was used.

| Input | Verdict | What the training seasons show |
| -------------------------- | -------------------- | ------------------------------------------------------------ |
| Starting gap | Holds up | 46% kept the place within 1.8 s, 11% beyond 4.8 s |
| Rival's delay | Holds up | Waiting two or three laps lifts the chance at every gap |
| Recent pace | Holds up | 41% when the chaser was clearly faster, 11% when clearly slower |
| Cars between | A step, not a trend | 22% with none, 15% with one, 35% with two, 30% with three or more |
| Tyre age, traffic at the rejoin, track temperature, pit-lane time, overtaking difficulty | Not confirmed | Each estimate's 95% interval includes no effect |

Table: Which inputs the training data support. Pace groups are the fastest and slowest fifths of pairs.

Four results set the limits of the model.

- **A smaller model does as well.** Leaving out one training season at a time, a model
  with only the gap, the delay and recent pace scored a log loss of 0.464, the same as
  the final model's 0.463 (difference 0.001, 95% interval -0.023 to +0.024). The
  gap-only curve scored 0.488.
- **The chances are too extreme.** In the same check, the final model's calibration
  slope was 0.74, where 1 means well calibrated. Its high chances should be read lower
  and its low chances higher. This is what a model with about eight successes per term
  tends to do.
- **Cars between is a step at two cars, and only from far back.** One car between made
  no clear difference. Two or more helped mostly at gaps of 4 to 6 s, where 31% of 58
  such pairs kept the place against 3% of 60 with no car between. At gaps under 1 s, no
  training pair had more than one car between. The model instead adds the same amount
  for every car, so with nine cars at a 1 s gap it gives 93%, a situation that never
  occurred. The interactive explorer now stops at three cars and warns when a setting
  has no past race behind it.
- **Undercuts got harder.** About 26% kept the place in 2018 to 2021, 20% in 2022 and
  18% in 2023. The model pools all seasons. When 2023 was left out and predicted, the
  final model expected 26% and the gap-only curve 22%, against 18% observed. Part of
  the gap comes from cars between: 28% of 2023 pairs had two or more, against 10% to
  23% in 2018 to 2021, and the straight-line term turns these into extra successes.

So we treat the window by gap and delay, with a pace adjustment, as the main finding.
The other shifts in the table above are exploratory.

## Do the results make sense?

The window behaves as a strategist would expect. The chance falls as the gap grows,
and the raw rates follow the curve: one-lap undercuts kept the place in 56% of pairs
within 1 s, 31% at 1 to 2 s, 24% at 2 to 3 s and 7% to 12% beyond 3 s. Undercuts had a
higher observed success rate than same-lap stops or stopping second in every gap range
up to 3 s, though teams chose which of these to do. A faster
chaser does better, and a longer wait by the rival helps the chaser. Three laps is a
sensible horizon: 108 of 126 immediate gains held for three laps, and 94 of 97 were
still ahead at five. One result runs against intuition: a hotter track went with a
slightly lower chance. The estimate is weak, and almost all of it comes from the
hottest fifth of pairs (above 43.5 °C: 14% against about 25% otherwise), which more
likely reflects which circuits are hot than temperature itself. We do not interpret
it. Why two or more cars between should help a chaser from far back is also unclear,
so we report it as a pattern, not a mechanism.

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
only. The training checks in Section 4.3 point the same way: undercuts worked less often
in later seasons, and 31% of 2025 pairs had two or more cars between against 23% in
training, which the cars-between term turns into extra predicted successes. That interval treats pairs as independent; pairs in the same race are related,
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

Faster recent pace moves these boundaries out, and two or more cars between may too,
mostly from far back. The other inputs are too uncertain to move them. A slow stop
moves them in. The rival may also not answer at all, and because the model runs a
little optimistic for recent seasons, a strategist should lean towards the shorter
boundaries.

## What the window means over many races

A simulation that plays out thousands of pit cycles from the fitted model shows what
these chances mean in practice. It assumes the model is correct, so it illustrates
the window rather than adding evidence for it. At a 1 s gap, 262 of 500 simulated
undercuts held; at 3 s, 99 of 500 held. Even a coin-flip decision fails half the time,
so a strategy should not be judged by a single result.

![Five hundred simulated pit cycles at a 1 s gap (top) and a 3 s gap (bottom), rival waiting one lap, normal stop. Blue dots held and orange dots did not. Illustration only.](../R/output/figures/report_monte_carlo_500.png)
