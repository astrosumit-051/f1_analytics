# The model

## Why this kind of model

A table of success rates by gap would be noisy, because 564 training pairs are spread
over 6 s of gap and two delay groups, and it would mix very different situations. A
model shares information across nearby gaps and lets us change one input while
holding the others fixed.

The outcome is yes or no, so we use **logistic regression**, which turns a weighted
sum of the inputs into a probability between 0 and 1. Pairs from the same race share
track, weather and tyre behaviour, so each race also gets its own baseline, a
**random intercept**, which stops one unusual race from driving the result. With only
108 training successes, a small model like this is safer than a flexible method such
as a random forest, and each input can be read as a shift of the window.

## The model in one equation

For pair $i$ in race $r$, the chance of success $p_{ir}$ is modelled as

$$\log\frac{p_{ir}}{1-p_{ir}} = \beta_0 + f(g_i) + \beta_D D_i + \beta_{Dg} D_i g_i + \sum_{k=1}^{7} \beta_k z_{ik} + u_r, \quad\text{with } u_r \sim N(0, \sigma^2).$$

- $g_i$ is the starting gap and $f$ a natural cubic spline with three degrees of
  freedom (knots at the training gaps' minimum, thirds and maximum). It lets the
  chance fall steeply at small gaps and level off at large ones.
- $D_i$ is 1 if the rival waited two or three laps and 0 if it waited one. The term
  $D_i g_i$ gives the longer-delay curve its own slope as well as its own level.
- $z_{ik}$ are the seven other inputs (Table 4), each standardised with its training
  mean and standard deviation after missing values are filled with the training
  median. A coefficient is the change in log-odds for a one-standard-deviation change.
- $u_r$ is the race's baseline, drawn from a normal distribution with spread $\sigma$.

The model has 13 fixed coefficients plus $\sigma$. It is fitted by maximum likelihood,
with the race baselines integrated out by 25-point Gauss-Hermite quadrature. A
prediction for a new race averages over all possible race baselines.

The **gap-only curve** is the same spline in an ordinary logistic regression, with
four coefficients and nothing else. The full model is only worth its extra inputs if
it forecasts better than this benchmark.

## The inputs

Every input is measured at the end of the reference lap, when the decision is made.

| Input | How it is measured | Why it might matter |
| ---------------------- | ------------------------------------------------ | ------------------------------------ |
| Tyre-age difference | Chaser's tyre age minus leader's, in laps. | Older tyres on the rival should help. |
| Circuit pit-lane time | Median pit-lane time at the circuit, training seasons. | What a stop costs at this track. |
| Traffic at the rejoin | Cars projected within 2 s ahead where the chaser rejoins (Section 3.2). | A chaser stuck behind slow cars loses its advantage. |
| Cars between | Cars between the two in race order. | Whether the chaser is stuck in a group. |
| Overtaking difficulty | On-track position changes per car per lap at the circuit, green-flag training laps. | How hard it is for the rival to pass back. |
| Recent pace difference | Chaser's median lap time minus leader's over the last three clean laps. Positive: chaser slower. | Whether the chaser is actually quicker. |
| Track temperature | On the reference lap, in °C. | How quickly new tyres warm up. |

Table: Table 4. The seven inputs besides the gap and the delay.

The actual length of the chaser's stop and the compound fitted are used only in the
extensions, because they are not known before the stop. Table 5 gives the fitted
coefficients; a negative sign lowers the chance of success.

| Term | Estimate | Standard error |
| ---------------------------------------- | ---------- | ---------- |
| Rival waits 2 or 3 laps | 1.00 | 0.31 |
| Recent pace (chaser slower) | -0.57 | 0.16 |
| Cars between | 0.42 | 0.14 |
| Tyre age (chaser older) | -0.26 | 0.16 |
| Track temperature | -0.20 | 0.15 |
| Traffic at the rejoin | -0.17 | 0.15 |
| Circuit pit-lane time | 0.06 | 0.14 |
| Overtaking difficulty | 0.06 | 0.15 |
| Race baseline spread | 0.50 | |

Table: Table 5. Final model fitted on 2018 to 2023, three-lap outcome, per standard deviation of each input.

Only the delay, recent pace and cars between are more than two standard errors from
zero. Tyre age has the expected sign but is weaker, and track temperature has the
opposite sign to the warm-up idea (Section 6.1).

## How we score a forecast

A forecast of 30% is neither right nor wrong on one race, so we score many forecasts
together. For each pair with outcome $y$ (1 or 0) and forecast $p$:

- **Log loss** averages $-\left[y \log p + (1-y)\log(1-p)\right]$ and punishes a confident
  wrong forecast heavily.
- **Brier score** averages $(p - y)^2$.
- **Calibration** asks whether events forecast at 30% happen about 30% of the time.
  The calibration slope is 1 for a well-calibrated model; below 1, the model's high
  chances are too high and its low chances too low.

Lower log loss and Brier score are better, and two models are compared only on the
same pairs.

## Choosing the final model on 2024

The proposal fixed a primary model: the gap, the delay and five inputs (tyre age,
pit-lane time, rejoin traffic, cars between, overtaking difficulty). Three more were
candidates: recent pace, track temperature and a term for the 2022 car rules. Adding
inputs after seeing results is an easy way to fool oneself, so before scoring 2024 we
wrote down a rule: a candidate joins only if it lowers both log loss and Brier score
on 2024.

| Model | 2024 log loss | 2024 Brier |
| ------------------------------------------- | ------------ | ------------ |
| Gap-only curve | 0.470 | 0.150 |
| Primary model | 0.422 | 0.136 |
| Primary + 2022 rules term | 0.426 | 0.139 |
| Primary + recent pace | 0.415 | 0.132 |
| Primary + track temperature | 0.417 | 0.133 |
| **Primary + pace + temperature (final model)** | **0.411** | **0.129** |

Table: Table 6. Scores on 2024 (139 pairs with a complete outcome, 18 races; lower is better).

Pace and temperature passed; the 2022 rules term did not. The primary model's gain
over the gap-only curve was clear (log-loss difference 0.048, 95% interval 0.012 to
0.089). The further gains from pace and temperature were within the noise, but they
met the rule fixed in advance. Because 2024 chose the model, its scores are
optimistic.

## Freezing, testing and uncertainty

The final model and the gap-only curve were then refitted on 2018 to 2024 and frozen:
their code, inputs and predictions were fixed and the file hashes recorded in the
project's decision log. Only then, after Sumit's written sign-off, was 2025 scored,
once. The 2026 season, under new car rules, was scored once as a description, with no
refitting. An earlier prototype had looked at some 2025 results before the freeze. It
used a different model and none of its numbers are used, but the 2025 test is not
completely untouched.

Uncertainty comes from resampling **whole races**, because pairs from the same race
are related. The window's 95% bands and crossing ranges come from 1,000 refits on
resampled races, and the ranges for score differences from 2,000 resamples. The bands
hold at each gap separately, not for the whole curve at once or for a single race. A
crossing can be missing in some refits: the one-lap 50% crossing appeared in 908 of
the 1,000.
