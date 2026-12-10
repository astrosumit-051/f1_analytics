# Do the results hold up?

A smooth, confident curve can still be wrong. We checked five things: whether the
results make sense, whether the three-lap rule drives them, which factors hold up on
seasons the model has not seen, how the model did on later seasons, and whether the
calculations are correct.

## Do the results make sense?

The window behaves the way a strategist would expect.

- **The chance falls as the gap grows, and the raw data agree.** Without any model,
  undercuts against a rival that stopped the next lap kept the place in 56% of pairs
  within 1 s (5 of 9), 31% at 1 to 2 s, 24% at 2 to 3 s and 7% to 12% beyond 3 s.
  This is close to the curve in Figure 2.
- **A rival that waits longer helps the chaser** at every gap, both in the raw rates
  and in the model.
- **A faster chaser does better.** In the fifth of pairs where the chaser had been
  quickest, 41% of undercuts held, against 11% in the fifth where it had been slowest.
- **Undercutting beat the alternatives in the raw data.** Up to 3 s, undercuts held
  more often than stopping on the same lap or stopping second, in every gap range,
  though teams chose which of these to do.

Two results go against intuition, and we do not try to explain either. A hotter track
went with a slightly lower chance, but almost all of this comes from the hottest fifth
of pairs (above 43.5 °C: 14% against about 25% otherwise). That more likely reflects
which circuits are hot than temperature itself. And more cars between went with more
success from far back (Section 3.2).

## Is three laps the right length?

To see whether the three-lap rule drives the results, we refitted the window on the
same 434 training pairs that have a result under all three rules (Table 9 and
Figure 3).

| Success judged | Share that succeeded | Next-lap stop: 25% point | 2 or 3 laps: 25% point |
| ------------------------------- | -------- | -------- | -------- |
| Right after both stops | 26.5% | 2.08 s | 2.71 s |
| Three laps later (used) | 22.4% | 1.77 s | 2.50 s |
| Five laps later | 21.7% | 1.70 s | 2.45 s |

Table: Table 9. The window under three lengths of follow-up, same 434 training pairs.

![Figure 3. The training window refitted on the same 434 pairs for the three rules. Left: the rival stops the next lap. Right: it waits two or three laps. Moving from "right after both stops" (dotted) to three laps (solid) removes short-lived gains; moving on to five laps (dashed) changes little.](../R/output/figures/horizon_window.png){width=5.8in}

Most short-lived gains are lost within three laps, and almost none after that: 108 of
126 cars that were ahead right after the stops were still ahead three laps later, and
94 of 97 of those were still ahead at five. Three laps catches most reversals while
keeping more pairs with a complete result than five laps would. (These 25% points
differ slightly from Section 5.1 because the pairs and the way of judging differ.)

## Which factors hold up

The final model has 13 weights but only 108 training successes, about eight per
weight. That is few, so we checked which factors can be trusted, using only the
training seasons. We left out one season at a time, refitted the model on the other
five, and predicted the season left out. No 2024 to 2026 result was used.

| Factor | Verdict | What the training seasons show |
| -------------------------- | -------------------- | ------------------------------------------------------------ |
| Gap | Holds up | 46% held within 1.8 s, 11% beyond 4.8 s |
| Rival's wait | Holds up | Waiting two or three laps raises the chance at every gap |
| Recent pace | Holds up | 41% when the chaser was clearly faster, 11% when clearly slower |
| Cars between | Side finding: a jump, not a steady trend | 22% with none, 15% with one, 35% with two, 30% with three or more |
| Tyre age, cars at the pit exit, track temperature, pit-lane time, overtaking difficulty | Not confirmed | For each, the 95% range includes no effect |

Table: Table 10. Which factors the training data support. Pace groups are the fifths of pairs where the chaser had been quickest and slowest.

Four results set the limits of the model.

- **A smaller model does just as well.** A model with only the gap, the rival's wait
  and recent pace had a log loss of 0.464 on the left-out seasons, the same as the
  final model's 0.463 (difference 0.001, 95% range -0.023 to +0.024). The gap-only
  curve scored 0.488.
- **The chances are too extreme.** The final model's calibration slope was 0.74. Its
  high chances should be read as somewhat lower and its low chances as somewhat
  higher. This is expected for a model with this few successes per weight.
- **Cars between only helps from two cars up, and only from far back.** Two or more
  cars between helped mostly at gaps of 4 to 6 s, where 31% of 58 such pairs held
  against 3% of 60 with no car between. Under 1 s, no training pair had more than one
  car between. The model instead adds the same amount for every extra car, so with
  nine cars between at a 1 s gap it gives 93%, a situation that never happened. We
  keep this factor in the model, because the model was locked and tested with it,
  but the window figures and the What-if tab set it to none. The Pit Wall tab replays
  real battles, so it uses each battle's actual count.
- **Undercuts got harder.** About 26% held in 2018 to 2021, 20% in 2022 and 18% in
  2023, but the model treats all seasons alike. Predicting 2023 from the other
  seasons, the final model expected 26% and the gap-only curve 22%, against 18% that
  actually held.

So the main finding is the window by gap and rival's wait, adjusted for pace. The
other shifts in Table 8 are only suggestions.

## Testing on new seasons

| Season | Role | Pairs (races) | Predicted | Actual | Log loss, final minus gap-only (95% range) |
| -------- | ------------------ | ---------- | ----------- | ----------- | ---------------------- |
| 2024 | Used to choose the model | 139 (18) | about 23% | 23% | -0.059 (flattering) |
| 2025 | Final test, run once | 114 (19) | 23.4% | 16.7% | -0.028 (-0.078 to +0.020) |
| 2026 | Description only | 44 (12) | 17.4% | 15.9% | -0.019 (-0.148 to +0.224) |

Table: Table 11. Seasons the model was not built on, three-lap success. A negative difference favours the final model.

![Figure 4. Average predicted success rate of each model against the actual rate in each of these seasons.](../R/output/figures/predicted_vs_observed.png){width=5.2in}

**On 2025, the extra factors were not clearly better.** The final model's log loss was
0.028 lower than the gap-only curve's, but the 95% range includes zero. This is close
to what the leave-one-season-out check predicted (0.025), and 114 pairs from 19 races
are too few to confirm a gain that small. Judged at the fixed lap, the difference was
-0.015 (-0.071 to +0.033), and the Brier scores were almost the same.

**Both models expected too many successes in 2025:** 23.4% and 22.6% against 16.7%, or
about 27 expected successes against 19. The 95% range for the actual rate (10.9% to
24.6%, treating pairs as unrelated) includes both predictions, so this is only a hint.
It matches the training checks: undercuts worked less often in later seasons, and 31%
of 2025 pairs had two or more cars between, against 23% in training, which the cars
between factor turns into extra expected successes.

**The most confident predictions failed.** In 2025, the 23 pairs given the highest
chances held 39% of the time, against an average prediction of about 55%. The single
most confident prediction in each season failed: 81% in 2025 and 97.8% in 2026. The
2026 pair had a tyre-age difference of -33 laps, outside anything seen in training
(-25 to +24). A high chance in unfamiliar conditions is not close to certain.

**2026 is too small to judge.** Seven of 44 pairs held (15.9%, 95% range 7.9% to
29.4%). The closer average prediction does not show that the model works under the new
car rules.

## Are the calculations right?

- **Data.** A separate script recomputed the timings, gaps, tyre-age differences, cars
  between and all five success measures for the 564 training pairs from the raw laps:
  6,768 values, with no differences beyond rounding. Rebuilding the data from the raw
  snapshot gives exactly the same files.
- **Two languages.** We first built the analysis in Python and then rewrote it in R.
  R gives the same numbers for every step that does not involve random draws, and a
  separate fit with the R package lme4 agrees with our own model code to within
  0.0001 for every weight.
- **Test rules.** Each test season was scored only once, and an automated check
  confirms that the R code that loads the data hides every 2025 and 2026 result.

These checks show that the numbers follow our definitions, not that the definitions
are right; the earlier parts of this section deal with that.
