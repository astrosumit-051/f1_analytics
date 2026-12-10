# Do the results hold up?

A smooth, confident curve can still be wrong. We checked whether the results make
sense, whether the success horizon drives them, which inputs survive a test on unseen
seasons, how the model did on later seasons, and whether the calculations are
correct.

## Do the results make sense?

The window behaves as a strategist would expect.

- **The chance falls as the gap grows, and the raw data agree.** Without any model,
  one-lap undercuts kept the place in 56% of pairs within 1 s (5 of 9), 31% at 1 to
  2 s, 24% at 2 to 3 s and 7% to 12% beyond 3 s, close to the curve in Figure 2.
- **A longer wait by the rival helps the chaser** at every gap, in the raw rates and
  in the model.
- **A faster chaser does better.** In the fastest fifth of pairs by recent pace, 41%
  of undercuts held, against 11% in the slowest fifth.
- **Undercutting beat the alternatives in the raw data.** Up to 3 s, undercuts held
  more often than same-lap stops or stopping second in every gap range, though teams
  chose which of these to do.

Two results run against intuition, and we do not interpret either. A hotter track went
with a slightly lower chance, but almost all of this comes from the hottest fifth of
pairs (above 43.5 °C: 14% against about 25% otherwise), which more likely reflects
which circuits are hot than temperature itself. And more cars between went with more
success from far back (Section 3.2).

## Is three laps the right horizon?

To see whether the choice of horizon drives the results, we refitted the window on
the same 434 training pairs with all three outcomes known (Table 9 and Figure 3).

| Success judged | Share that succeeded | 1 lap: 25% point | 2 or 3 laps: 25% point |
| ------------------------------- | -------- | -------- | -------- |
| When both have stopped | 26.5% | 2.08 s | 2.71 s |
| After three more laps (used) | 22.4% | 1.77 s | 2.50 s |
| After five more laps | 21.7% | 1.70 s | 2.45 s |

Table: Table 9. The window under three success horizons, same 434 training pairs.

![Figure 3. The training window refitted on the same 434 pairs for the three horizons. Left: rival waits one lap. Right: two or three laps. Moving from "when both have stopped" (dotted) to three laps (solid) removes temporary gains; moving on to five laps (dashed) changes little.](../R/output/figures/horizon_window.png){width=5.8in}

Most temporary gains are lost within three laps, and almost none after: 108 of 126
immediate gains held for three laps, and 94 of 97 of those were still ahead at five.
Three laps captures most reversals while keeping more complete follow-ups than five.
(These 25% points differ slightly from Section 5.1 because the sample and clock
differ.)

## Which inputs hold up

The final model has 13 fixed coefficients for 108 training successes, about eight per
coefficient. We therefore checked which inputs can be trusted, using the training
seasons alone: each season was left out in turn, the model refitted on the other five,
and the left-out season predicted. No 2024 to 2026 result was used.

| Input | Verdict | What the training seasons show |
| -------------------------- | -------------------- | ------------------------------------------------------------ |
| Starting gap | Holds up | 46% held within 1.8 s, 11% beyond 4.8 s |
| Rival's delay | Holds up | Waiting two or three laps lifts the chance at every gap |
| Recent pace | Holds up | 41% when the chaser was clearly faster, 11% when clearly slower |
| Cars between | Side finding: a step, not a trend | 22% with none, 15% with one, 35% with two, 30% with three or more |
| Tyre age, traffic at the rejoin, track temperature, pit-lane time, overtaking difficulty | Not confirmed | Each estimate's 95% interval includes no effect |

Table: Table 10. Which inputs the training data support. Pace groups are the fastest and slowest fifths of pairs.

Four results set the limits of the model.

- **A smaller model does as well.** A model with only the gap, the delay and recent
  pace scored a log loss of 0.464 on the left-out seasons, the same as the final
  model's 0.463 (difference 0.001, 95% interval -0.023 to +0.024). The gap-only curve
  scored 0.488.
- **The chances are too extreme.** The final model's calibration slope was 0.74.
  Its high chances should be read lower and its low chances higher, as expected for
  a model with this few successes per coefficient.
- **Cars between is a step at two cars, and only from far back.** Two or more cars
  helped mostly at gaps of 4 to 6 s, where 31% of 58 such pairs held against 3% of 60
  with no car between. Under 1 s, no training pair had more than one car between. The
  model instead adds the same amount for every car, so with nine cars at a 1 s gap it
  gives 93%, a situation that never occurred. We keep the term in the model, which was
  frozen and tested with it, but the window figures and the What-if tab hold it at none.
  The Pit Wall tab replays real battles, so it uses each battle's actual count.
- **Undercuts got harder.** About 26% held in 2018 to 2021, 20% in 2022 and 18% in
  2023, but the model pools all seasons. Predicting 2023 from the other seasons, the
  final model expected 26% and the gap-only curve 22%, against 18% observed.

So the main finding is the window by gap and delay, with a pace adjustment. The other
shifts in Table 8 are exploratory.

## Testing on new seasons

| Season | Role | Pairs (races) | Predicted | Observed | Log loss, final minus gap-only (95% interval) |
| -------- | ------------------ | ---------- | ----------- | ----------- | ---------------------- |
| 2024 | Used to choose the model | 139 (18) | about 23% | 23% | -0.059 (optimistic) |
| 2025 | Locked test, run once | 114 (19) | 23.4% | 16.7% | -0.028 (-0.078 to +0.020) |
| 2026 | Description only | 44 (12) | 17.4% | 15.9% | -0.019 (-0.148 to +0.224) |

Table: Table 11. Held-out seasons, three-lap outcome. A negative difference favours the final model.

![Figure 4. Average predicted success rate of each model against the observed rate in each held-out season.](../R/output/figures/predicted_vs_observed.png){width=5.2in}

**The extra inputs were not clearly better on 2025.** The final model's log loss was
0.028 lower than the gap-only curve's, but the interval includes zero. This is close
to what the leave-one-season-out check predicted (0.025), and 114 pairs from 19 races
are too few to confirm a gain that small. On the common-lap outcome the difference was
-0.015 (-0.071 to +0.033), and the Brier scores were almost equal.

**Both models predicted too many successes in 2025:** 23.4% and 22.6% against 16.7%,
or about 27 expected successes against 19. The observed rate's 95% interval (10.9% to
24.6%, treating pairs as independent) contains both predictions, so this is
suggestive only. It fits the training checks: undercuts worked less often in later
seasons, and 31% of 2025 pairs had two or more cars between, against 23% in training,
which the cars-between term turns into extra predicted successes.

**The most confident forecasts failed.** In 2025, the 23 pairs given the highest
chances held 39% of the time against an average forecast of about 55%. The two most
confident held-out forecasts both failed: 81% in 2025 and 97.8% in 2026. The 2026 pair
had a tyre-age difference of -33 laps, outside anything seen in training (-25 to +24).
A high chance outside familiar conditions is not near certainty.

**2026 is too small to judge.** Seven of 44 pairs held (15.9%, 95% interval 7.9% to
29.4%). The closer average forecast does not show that the model transfers to the new
car rules.

## Are the calculations right?

- **Data pipeline.** An independent script recomputed the clocks, gaps, tyre-age
  differences, cars between and all five outcomes for the 564 training pairs from the
  raw laps: 6,768 values, with no disagreement beyond rounding. The pipeline also
  rebuilds byte for byte from the raw snapshot.
- **Two languages.** The analysis was built in Python and rewritten in R. R
  reproduces every deterministic number, and a separate fit with the R package lme4
  agrees with our own likelihood code to within 0.0001 in every coefficient.
- **Holdout rules.** Each held-out season was scored once, and an automated check
  confirms that the R data loader withholds every 2025 and 2026 outcome.

These checks show that the numbers follow the definitions, not that the definitions
are right; the earlier parts of this section address that.
