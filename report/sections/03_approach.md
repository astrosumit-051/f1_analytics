# How we estimate the window

::: {custom-style="Takeaway"}
**In brief.** A statistical model turns the starting gap and the race situation into a chance of success. Each race gets its own baseline, so one unusual race cannot drive the result. We used the 2024 season like a practice exam to choose which extra features to keep, under a rule written down beforehand, and kept 2025 locked until the model was frozen.
:::

**Why a model and not just a table.** The simplest answer would be a table of how
often undercuts worked at each range of gaps. We report that table as a check
(section 4.3), but on its own it is noisy, because 564 training pairs are spread over
6 s of gap and two delay groups. It also mixes different situations: some chasers were
faster than the rival, and some had cars between them. A model shares information
across nearby gaps, and it lets us ask what happens when one thing changes and
everything else stays the same.

**The model in plain words.** Each part of the model matches a feature of the
problem.

- *A yes-or-no outcome.* The chaser either kept the place or did not, so we use a
  logistic regression. It turns a weighted sum of the features into a probability
  between 0 and 1.
- *A smooth curve over the gap.* The chance does not have to fall in a straight line
  as the gap grows, so the gap enters as a smooth curve (a natural spline with three
  degrees of freedom) rather than a single slope.
- *The rival's delay as a scenario.* The delay is not known when the chaser pits, so
  we do not treat it as an input. Instead we draw a separate curve for each delay. A
  rival who waits two or three laps gets its own level and its own slope over the gap.
- *A baseline for each race.* Pairs in the same race share the track, the weather and
  the tyre behaviour. Each race therefore gets its own baseline (a random intercept),
  so twenty pairs from one unusual race count as one race's worth of evidence, not
  twenty separate pieces. Predictions are made for a new, typical race.
- *Only what the pit wall knows.* Every feature is measured at the end of the lap
  before the first stop, which is when the decision is made.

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
| Track temperature | How quickly new tyres warm up. |

Table: What the final model uses.

**Choosing the features without peeking.** The first seven rows of that table made up
the *primary model* planned in the proposal. Three more terms were candidates: recent
pace difference, track temperature, and a term for the car rules in force from 2022.
Before scoring them, we wrote down the rule: a term is added only if it improves both
log loss and Brier score on 2024. Recent pace and track temperature passed and joined
the *final model*. The 2022 rules term did not.

**Testing it honestly.** Every model has to beat the *gap-only curve*, the same smooth
curve with no other information. The final model was refitted on 2018 to 2024, frozen
by recording its exact inputs and code, and scored once on the locked 2025 season. The
2026 season, the first under new technical rules, was scored once afterwards as a
description only.

**Why this model suits the question.** We have only 108 training successes. A more
flexible method, such as a random forest, would have too little data to learn from and
would be hard to read on a pit wall. A lap-time simulation would need assumptions
about tyre wear that we cannot check. A logistic model is small enough for these data,
gives a probability directly, and lets each feature be read as a shift of the window,
which is what a strategist needs. Appendix A.2 gives the exact specification, the 2024
scores and the fitted coefficients.

## Assumptions

The window is only as good as the assumptions behind it. We list each one, what it
means in practice, and where we check it.

1. **The rival responds within three laps.** The window applies only when the leader
   stops one to three laps after the chaser. It says nothing about cycles where the
   rival stays out, which are the majority (56% on the same stop cycle, section 2).
2. **The cycle stays clean.** Every lap is green and dry, timing is complete, and
   neither car stops again before the comparison lap. A local yellow flag anywhere in
   the cycle removes the pair, so the window applies to fully green cycles. This is
   stricter than "no safety car" (section 5 and Appendix A.5).
3. **Positions are judged at the end of each lap.** A pass and re-pass within the same
   lap cannot be seen.
4. **Races differ, but pairs within a race are alike.** Each race shifts the chance
   for every pair in it by the same amount (on the log-odds scale), and these shifts
   follow a normal distribution across races. Pairs in different races are
   independent.
5. **The shape of the model.** The gap acts through a smooth curve. The rival's delay
   changes both the level and the slope over the gap. Every other feature shifts the
   log-odds by a fixed amount per unit, the same at every gap. In the extension that
   adds a slow stop, the slow stop is assumed to have the same effect at every gap and
   delay.
6. **Only features known at decision time.** Nothing measured after the chaser's stop
   enters the model. Where recent pace is missing (about 3% of core pairs), it is
   filled with the training median.
7. **Missing outcomes are set aside.** Pairs whose follow-up was interrupted are
   dropped, not counted as failures. This assumes the dropped pairs are not very
   different from the rest. Appendix A.6 checks this: counting the known failures
   among them moves the training success rate by about one point (22.8% against
   21.9%).
8. **Association, not cause.** Every undercut in the data was chosen by a team that
   expected it to work, and the rival chose its own delay. The window says how often
   these chosen undercuts worked. Applying it to a new decision assumes that decision
   looks like the ones teams have made before.
9. **The past is a guide to the next season.** The model assumes that racing in 2018
   to 2024 resembles the season it is applied to. The 2025 test checks this once. The
   2026 season is under new rules and is only described.
