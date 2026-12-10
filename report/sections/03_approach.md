# Method

A table of success rates by gap would be noisy, because 564 training pairs are spread
over 6 s of gap and two delay groups, and it would mix different situations. We
therefore fit a model that shares information across nearby gaps and lets us change
one factor while holding the others fixed.

The model is a **logistic regression with a random intercept for each race**. The
outcome is yes or no, so logistic regression fits it and returns a probability. The
gap enters as a smooth curve (a natural spline with three degrees of freedom). The
rival's delay is not known when the chaser pits, so we draw a separate curve for each
delay instead of treating it as an input. Pairs in the same race share track, weather
and tyre behaviour, so each race gets its own baseline, and one unusual race cannot
drive the result. Every feature is measured at the end of the lap before the first
stop, when the decision is made.

| Feature | Why it matters |
| ---------------------------------------- | -------------------------------------------------- |
| Starting gap | The headline number on the timing screen. |
| Rival's delay (one lap, or two to three) | How quickly the rival covers. Shown as two curves. |
| Tyre-age difference | Older tyres on the rival should help the undercut. |
| Circuit's median pit-lane time | What a stop costs at this track. |
| Projected traffic at the rejoin | Whether the chaser comes out behind slower cars. |
| Cars between the two drivers | Whether the chaser is stuck in traffic. |
| Circuit overtaking difficulty | How hard it is for the rival to pass back. |
| Recent pace difference, last three laps | Whether the chaser is actually quicker. |
| Track temperature | How quickly new tyres warm up. |

Table: Features in the final model.

The first seven features formed the model planned in the proposal. Before looking at
2024, we wrote down a rule: a candidate term joins only if it improves both log loss
and Brier score on 2024. Recent pace and track temperature passed; a term for the 2022
car rules did not. The final model was then refitted on 2018 to 2024, frozen, and
scored once on 2025. With only 108 training successes, a small model like this is
safer than a flexible method such as a random forest, and each feature can be read as
a shift of the window.

**Assumptions.**

1. The rival responds within one to three laps, and the cycle stays green and dry.
2. Positions are judged at lap ends, so a pass and re-pass within a lap is not seen.
3. Race baselines follow a normal distribution, and pairs in different races are
   independent.
4. The gap acts through a smooth curve, the delay changes its level and slope, and
   every other feature shifts the log-odds by a fixed amount at every gap. This does
   not hold for cars between the two drivers (Section 4.3).
5. Missing outcomes are not very different from the rest. This choice matters: the training
   success rate is 22.8% when they are left out, 21.9% with a two-part estimate, and
   19.8% if all 73 known failures among them are counted, a drop of 3.1 points.
6. The results are associations. Teams chose when to undercut, and rivals chose their
   delay.
7. Racing in 2018 to 2024 resembles the season the model is applied to. Undercuts
   worked less often in 2022 and 2023 than before, so this is doubtful (Section 5).
