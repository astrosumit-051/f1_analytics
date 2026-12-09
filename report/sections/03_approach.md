# How we estimate the window

::: {custom-style="Takeaway"}
**In plain terms.** The model turns the starting gap and the race situation into a conditional chance of success. Race baselines and resampling account for shared race conditions, though influential races can still matter. The 2024 season selected extra features under a rule written down beforehand. An earlier prototype had exposed some 2025 outcomes before the freeze (D-011); the recorded evaluation therefore has a holdout-exposure caveat.
:::

**Why a model and not just a table.** The simplest answer would be a table of how
often undercuts worked in each gap band. We report that table too (section 4.3), but
on its own it is noisy, because 564 training pairs are spread over 6 s of gap and two
delay groups. It also mixes situations: some chasers were faster, some had cars
between them and the rival. A model shares information across nearby gaps and lets
us ask what happens when one thing changes and the rest stays fixed.

**The model in plain words.** Each choice matches a feature of the problem:

- *A yes-or-no outcome.* The chaser either kept the place or did not, so we use a
  logistic regression, which turns a weighted sum of the features into a probability
  between 0 and 1.
- *A smooth curve over the gap.* The chance need not fall in a straight line as the
  gap grows, so the gap enters as a smooth curve (a natural spline with three degrees
  of freedom) rather than a single slope.
- *The rival's delay as a scenario.* A rival who waits two or three laps gets its own
  level and its own slope over the gap. The delay is not known when the chaser pits,
  so we show a separate curve for each delay rather than treating it as a feature.
- *A baseline for each race.* Pairs in the same race share the track, the weather and
  the tyre behaviour. Each race therefore gets its own baseline (a random intercept),
  to model correlation among pairs within a race. Whole-race resampling also keeps
  that clustering intact. Predictions are made for a new race, averaging over race
  baselines.
- *Decision-time features, with an important exception.* Pair-specific inputs use the
  lap before the first stop. Circuit summaries pool 2018-2023 races; for circuits
  absent from training, the builder uses their first later race's pit-lane times.
  That exception is retrospective information, not a prospective input (section 5).

| Feature | Why a strategist would care |
| ---------------------------------------- | -------------------------------------------------- |
| Starting gap | The headline number on the timing screen. |
| Rival's delay (one lap, or two to three) | How quickly the rival covers. Shown as two scenarios. |
| Tyre-age difference | Older tyres on the rival should help the undercut. |
| Circuit's median pit-lane time | What a stop costs at this track. |
| Projected traffic at the rejoin | Whether the chaser will come out behind slower cars. |
| Cars between the two drivers | Whether the chaser is stuck in traffic. |
| Circuit overtaking difficulty | How hard it is for the rival to pass back. |
| Recent pace difference, last three laps | Whether the chaser is actually quicker than the rival. |
| Track temperature | How quickly new tyres come up to temperature. |

Table: What the final model uses.

**Choosing the features without peeking.** The first seven rows of that table made up
the primary model planned in the proposal. Three more terms were candidates: recent
pace difference, track temperature and a term for the car rules in force from 2022. We wrote down the rule before scoring them: a term enters only if it
improves both log loss and Brier score on 2024. Recent pace and track temperature
passed and joined the *final model*; the post-2022 term did not.

**Testing it honestly.** Every model has to beat the *gap-only curve*, the same smooth
curve with no other information. The final model was refitted on 2018 to 2024,
frozen by recording its exact inputs and code, and scored once on the locked 2025
season. The 2026 season, the first under the new technical rules, was scored once
afterwards as a description.

**Why this model suits the question.** With 108 training successes, a flexible method
such as a random forest would have too little data to learn from and would be hard
to read on a pit wall. A lap-time simulation would need tyre-wear assumptions we
cannot check. A logistic model is small enough for these data, gives a probability
directly, and each feature can be read as a shift of the window, which is what a
strategist needs. Appendix A.2 gives the exact specification, the 2024 scores and the
fitted coefficients.

## Assumptions

The window is only as good as the assumptions behind it. We state each one, what it
means in practice, and where we check it.

1. **The rival responds within three laps.** The window is conditional on the leader
   stopping one to three laps after the chaser. It says nothing about cycles where the
   rival stays out, which are the majority (56% on the same stop cycle; section 2).
2. **The cycle stays clean.** Every lap is green and dry, timing is complete, and
   neither car stops again before the comparison lap. A local yellow flag anywhere in
   the cycle removes the pair, so the window applies to fully green cycles, which is
   narrower than "no safety car" (section 5 and Appendix A.5).
3. **Positions are judged at lap ends.** A pass and re-pass within the same lap is
   invisible.
4. **Races differ, pairs within a race are alike.** Each race shifts every pair in it
   by the same amount on the log-odds scale, and these shifts follow a normal
   distribution across races. Pairs in different races are independent.
5. **The shape of the model.** The gap acts through a smooth curve; the rival's delay
   changes both the level and the slope over the gap; every other feature shifts the
   log-odds by a fixed amount per unit, the same at every gap. A slow stop, in the
   extension that adds it, is assumed to have the same effect at every gap and delay.
6. **Prospective availability is not fully met.** Pair-specific inputs use the
   reference lap, but circuit aggregates and the unseen-circuit fallback have the
   retrospective limitations above. Missing recent pace (about 3% of core pairs)
   is filled with the training median.
7. **Missing outcomes are set aside.** Pairs whose follow-up was interrupted are
   dropped, not counted as failures. This assumes the dropped pairs are not very
   different from the rest. Including known failures lowers the training success
   rate from 22.8% to 19.8%; a separate two-part estimate is 21.9% (Appendix A.6).
   Neither sensitivity calculation rules out selection bias.
8. **Association, not cause.** Every undercut in the data was chosen by a team that
   expected it to work, and the rival chose its delay. The window says how often
   these chosen undercuts worked. Applying it to a new call assumes that call looks
   like the ones teams have made before.
9. **The past is a guide to the next season.** The model assumes 2018 to 2024 racing
   resembles the season it is applied to. The 2025 test checks this once; 2026 is
   under new rules and is only described.
