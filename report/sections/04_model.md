# The model

## Why this kind of model

A simple table of success rates by gap would be noisy: 564 training pairs spread over
6 s of gap and two kinds of rival response leaves few pairs in each cell, and each
cell would mix very different situations. A model shares information between nearby
gaps, and lets us change one factor while keeping the others the same.

The outcome is yes or no, so we use **logistic regression**. It adds up the factors,
each with its own weight, and turns the total into a chance between 0% and 100%.
Pairs from the same race share the track, weather and tyres, so each race also gets
its own starting level (statisticians call this a *random intercept*). This stops one
unusual race from driving the result. With only 108 successes in training, a small
model like this is safer than a more flexible method such as a random forest, and
each factor can be read as a shift of the window.

## The model in one equation

For pair $i$ in race $r$, the chance of success $p_{ir}$ is modelled as

$$\log\frac{p_{ir}}{1-p_{ir}} = \beta_0 + f(g_i) + \beta_D D_i + \beta_{Dg} D_i g_i + \sum_{k=1}^{7} \beta_k z_{ik} + u_r, \quad\text{with } u_r \sim N(0, \sigma^2).$$

In words: the left side turns the chance into a scale with no upper or lower limit
(the *log-odds*), so that the factors can simply be added on the right.

- $g_i$ is the gap, and $f$ is a smooth curve (a natural cubic spline with three
  degrees of freedom, with its bend points at the smallest training gap, the
  one-third and two-thirds points, and the largest). It lets the chance fall steeply
  at small gaps and level off at large ones.
- $D_i$ is 1 if the rival waited two or three laps and 0 if it stopped the next lap.
  The $D_i g_i$ term lets the longer-wait curve fall at its own rate as well as sit at
  its own height.
- $z_{ik}$ are the seven other factors (Table 4). Each is put on a common scale: we
  subtract its training average and divide by its training spread (standard
  deviation), after filling any missing value with the training middle value. So each
  weight $\beta_k$ shows the effect of a typical-sized change in that factor.
- $u_r$ is the race's own starting level. The levels vary around zero with spread
  $\sigma$.

The model has 13 weights plus $\sigma$. We fitted it by the standard method of
maximum likelihood (choosing the weights that make the observed results most likely),
averaging over the possible race levels with a numerical method called 25-point
Gauss-Hermite quadrature. For a new race, whose level is unknown, a prediction
averages over all possible race levels.

The **gap-only curve** is the same smooth gap curve on its own, with four weights and
nothing else. The full model is only worth its extra factors if it predicts better
than this simple benchmark.

## The factors

Every factor is measured at the end of the decision lap, when the team decides.

| Factor | How it is measured | Why it might matter |
| ---------------------- | ------------------------------------------------ | ------------------------------------ |
| Tyre-age difference | Laps on the chaser's tyres minus laps on the rival's. | Older tyres on the rival should help the chaser. |
| Pit-lane time | Typical (median) pit-lane time at the track in the training seasons. | What a stop costs at this track. |
| Cars at the pit exit | Cars expected within 2 s ahead where the chaser rejoins (Section 3.2). | A chaser stuck behind slow cars loses its advantage. |
| Cars between | Cars between the two in race order. | Whether the chaser is stuck in a group. |
| Overtaking difficulty | How often cars change places on track at that circuit, per car per lap, in green-flag training laps. | How hard it is for the rival to pass back. |
| Recent pace difference | Chaser's typical lap time minus the rival's over the last three clean laps. Positive means the chaser was slower. | Whether the chaser is actually quicker. |
| Track temperature | On the decision lap, in °C. | How quickly new tyres warm up. |

Table: Table 4. The seven factors besides the gap and the rival's wait.

How long the chaser's stop actually took, and which tyre it fitted, are used only in
the extra analyses (Section 5.3), because they are not known before the stop. Table 5
gives the fitted weights. A positive weight raises the chance of success and a
negative weight lowers it.

| Factor | Weight | Uncertainty (standard error) |
| ---------------------------------------- | ---------- | ---------- |
| Rival waits 2 or 3 laps | 1.00 | 0.31 |
| Recent pace (chaser slower) | -0.57 | 0.16 |
| Cars between | 0.42 | 0.14 |
| Tyre age (chaser's older) | -0.26 | 0.16 |
| Track temperature | -0.20 | 0.15 |
| Cars at the pit exit | -0.17 | 0.15 |
| Pit-lane time | 0.06 | 0.14 |
| Overtaking difficulty | 0.06 | 0.15 |
| Spread between races ($\sigma$) | 0.50 | |

Table: Table 5. Final model fitted on 2018 to 2023, three-lap success. Except for the rival's wait, each weight is for a typical-sized change in the factor.

A weight is only convincing when it is more than about twice its uncertainty. Only
the rival's wait, recent pace and cars between pass that test. Tyre age points the
expected way but is weaker, and track temperature points the opposite way to the
warm-up idea (Section 6.1).

## How we score predictions

A prediction of 30% is neither right nor wrong for one race, so we score many
predictions together. For each pair with result $y$ (1 for success, 0 for failure)
and predicted chance $p$:

- **Log loss** averages $-\left[y \log p + (1-y)\log(1-p)\right]$. It is an error
  score that punishes confident wrong predictions heavily.
- **Brier score** averages $(p - y)^2$, the squared distance between the chance and
  what happened.
- **Calibration** asks whether things predicted at 30% happen about 30% of the time.
  We sum it up with the *calibration slope*: 1 is ideal, and below 1 means the model's
  high chances are too high and its low chances too low.

For log loss and Brier score, lower is better. We only compare two models on the same
pairs.

## Choosing the final model on 2024

The proposal set a main model in advance: the gap, the rival's wait and five factors
(tyre age, pit-lane time, cars at the pit exit, cars between, overtaking difficulty).
Three more were candidates: recent pace, track temperature and a marker for the 2022
car rules. Adding factors after seeing results is an easy way to fool yourself, so
before scoring 2024 we wrote down a rule: a candidate joins only if it lowers both
the log loss and the Brier score on 2024.

| Model | 2024 log loss | 2024 Brier |
| ------------------------------------------- | ------------ | ------------ |
| Gap-only curve | 0.470 | 0.150 |
| Main model | 0.422 | 0.136 |
| Main + 2022 rules marker | 0.426 | 0.139 |
| Main + recent pace | 0.415 | 0.132 |
| Main + track temperature | 0.417 | 0.133 |
| **Main + pace + temperature (final model)** | **0.411** | **0.129** |

Table: Table 6. Scores on 2024 (139 pairs with a result, 18 races; lower is better).

Pace and temperature passed the rule; the 2022 rules marker did not. The main model
clearly beat the gap-only curve (log loss lower by 0.048, 95% range 0.012 to 0.089).
The extra gains from pace and temperature were too small to tell apart from chance,
but they met the rule we set in advance. Because 2024 was used to choose the model,
its 2024 scores look better than they really are.

## Locking the model, testing it and measuring uncertainty

Next we refitted the final model and the gap-only curve on 2018 to 2024 and locked
them: their code, factors and predictions were fixed, and fingerprints of the files
(hashes) were recorded in the project's decision log. Only then, after Sumit's
written approval, was 2025 scored, once. The 2026 season, under new car rules, was
also scored once, only to describe it, with no refitting. An earlier prototype had
looked at some 2025 results before the model was locked. It used a different model
and none of its numbers are used here, but the 2025 test is not completely untouched.

We measured uncertainty by re-running the analysis many times on random sets of
**whole races** drawn from the data (bootstrapping), because pairs from the same race
are linked. The window's 95% ranges come from 1,000 such re-runs, and the ranges for
differences in scores from 2,000. Each range holds at one gap at a time, not for the
whole curve at once or for one particular race. A crossing point can be missing in
some re-runs: the next-lap 50% point appeared in 908 of the 1,000.
