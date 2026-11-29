# Model

::: {custom-style="Takeaway"}
**In plain terms.** The model turns the starting gap and the race situation into a chance of success. Each race gets its own baseline, so one unusual race cannot drive the result. The 2024 season was used like a practice exam to choose which extra features to keep, under a rule written down beforehand.
:::

**Specification.** The window model is a logistic regression for sustained success
with a random intercept for each race, because pairs in one race share conditions and
stops. The starting gap enters as a natural cubic spline with three degrees of
freedom. The rival's delay enters as a shift for two-to-three-lap delays and a
delay-by-gap slope. The other decision-time terms are:

- tyre-age difference;
- the circuit's median pit-lane time;
- projected rejoin traffic: cars that would be within 2 s ahead after the stop,
  projected at the reference lap;^[Decision D-006.]
- cars between the two drivers;
- circuit overtaking difficulty.

The model is fitted by maximum likelihood with 25-node Gauss-Hermite quadrature over
the race intercept. Predictions are for a new race, so the intercept is integrated
out. The gap-only baseline is the same spline in a plain logistic
regression.^[`models/core.py`.]

**Selection on 2024.** Three candidate terms were tried: recent pace difference,
track temperature and a post-2022 era term. The rule for adding them was committed
before the code that scored 2024 and was not changed afterwards: a term enters if it
lowers both log loss and Brier score on 2024.^[Rule: `models/tune.py`.] On 139 core
2024 pairs with a complete outcome (18 races):^[`models/output/tuning/tune_metrics.csv`.]

| Model | Log loss | Brier |
| --- | --- | --- |
| Gap-only baseline | 0.470 | 0.150 |
| Primary model | 0.422 | 0.136 |
| + era | 0.426 | 0.139 |
| + recent pace difference | 0.415 | 0.132 |
| + track temperature | 0.417 | 0.133 |
| **+ pace + temperature (final model)** | **0.411** | **0.129** |

Table: Scores on the 2024 selection season (lower is better).

The primary model's gain over the baseline is clear: a log-loss difference of 0.048,
with a race-bootstrap 95% interval of 0.012 to
0.092.^[`models/output/tuning/tune_differences.csv`.] The further gains from pace and
temperature are inside the bootstrap noise, but they met the rule fixed in advance, so
the final model includes both.^[Model `final_v1`, decision D-010.] It has 13 fixed
effects plus the race SD, more than the proposal's limit of about ten for 108 training
successes. We report this as a limitation rather than change the rule after seeing
2024. Adding 68 training teammate pairs barely changes the fit (2024 log loss 0.421
against 0.422).^[`models/output/tuning/teammate_sensitivity.csv`.]

**Final model, fitted on 2018 to 2023.** Standardised coefficients, with standard
errors in brackets:^[`models/output/coefficients.csv`.]

- shift for a two-to-three-lap delay: 1.00 (0.31);
- tyre-age difference: −0.26 (0.16);
- cars between: 0.43 (0.14);
- recent pace difference: −0.57 (0.16), so a slower chaser has a lower chance;
- track temperature: −0.20 (0.15);
- pit-lane median, rejoin traffic and overtaking difficulty: each within one standard
  error of zero;
- race SD: 0.50.

Track temperature's sign (hotter track, lower chance) runs against the usual tyre
warm-up story, and its standard error is close to its size, so it is a predictive
term, not an effect. Section 5 turns these coefficients into shifts of the window.

For the locked test, the final model was refitted on 2018 to 2024 and scored on 2025
once.^[`evaluation/LOCKED_TEST.md`.]
