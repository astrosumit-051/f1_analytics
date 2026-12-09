# Limitations and next steps

::: {custom-style="Takeaway"}
**In plain terms.** The window describes what happened when teams chose to undercut, not what would happen if any car tried. It covers clean cycles in which the rival responded, and the held-out seasons are too small to confirm small improvements.
:::

- **Chosen, not assigned.** Every observed undercut was chosen by a team that expected
  it to work, and the rival chose its delay. The effects of gap and delay are
  associations within these chosen cycles, not proof of what an undercut would do in
  any situation.
- **Only cycles where the rival answered.** The curve assumes the rival responds
  within three laps. A rival on the same stop cycle did not respond within three laps
  in 56% of training chaser stops, so the window describes the subset of attempts
  where it did. A pit wall has to combine the window with its own estimate of whether
  the rival will answer.
- **Only fully green cycles.** A local yellow flag anywhere in the cycle removes the
  pair, and in training those cycles had nearly double the immediate success. The
  window does not cover them, nor safety cars or rain.
- **Small test seasons.** 2025 has 114 scored pairs in 19 races and 2026 has 44 in 12.
  The score intervals do not establish a gain over the gap-only curve. Calibration
  errors are descriptive: no race-aware calibration-error interval was saved.
- **Retrospective circuit inputs.** At a circuit with no training race, the builder
  uses its first later race's pit-lane median. Four core pairs at Sepang in 2026 are
  affected; no 2025 core pair is affected. These inputs were unavailable before the
  race. Even within training, full-period circuit summaries are reused across
  season cross-validation folds, so that check is not a full test of a prospective
  feature pipeline. The archived results are preserved and labelled accordingly.
- **Incomplete outcome follow-up.** The training complete-case rate is 108/473
  (22.8%). Of 91 missing follow-ups, 73 chasers were already behind at the comparison
  lap and could not meet the sustained-success definition. Including those definite
  failures gives 108/546 (19.8%), 3.1 percentage points lower. This is a sensitivity
  calculation, not a change to the frozen outcome rule.
- **Lap-end positions.** Passes and re-passes within a lap are invisible.
- **Missing context.** Car setup, fuel load and tyre temperature are not in the data.
  The projected traffic at the rejoin barely tracks the traffic actually met, so the
  model says nothing reliable about traffic.
- **Unusual situations.** The two most confident held-out predictions both failed
  (81% in 2025 and 97.8% in 2026). The 2026 pair had a tyre-age difference of −33
  laps, outside anything seen in training. The window should not be trusted far
  outside the conditions it was fitted on.
- **A model near its size limit.** The final model has 13 fixed effects for 108
  training successes, more than the proposal's target of about ten, and track
  temperature entered on a 2024 gain inside the noise.
- **Deleted laps.** Laps whose time was deleted for track limits are treated as
  missing timing, which removes 114 otherwise usable pairs. It is the first rule we
  would change.

Appendix A.6 gives the full technical account, including how missing outcomes were
checked and how an earlier prototype's early look at 2025 was handled.

**Next steps.** In order of value to a strategist:

1. Model the rival's response as its own outcome, so the window can be combined with
   the chance that the rival answers at all, giving the chance a pit wall actually
   faces at the moment of the call.
2. Keep laps deleted for track limits, which would add back 114 pairs.
3. Replace the projected traffic with a measure that tracks the traffic actually met.
4. Flag unsupported features and combinations; withhold operational recommendations
   when support is inadequate. Do not silently clip inputs to a different scenario.
5. Re-test the window on a full season under the 2026 rules before using it there.

## What is delivered and where it is useful

The project delivers a reproducible historical cohort, conditional probability
curves with uncertainty, a gap-only benchmark, saved later-season evaluations,
descriptive extensions, an assumption-based simulator, and two R Shiny views. The
December 9 audit independently checked 6,768 quantities across all 564 training
core pairs against the raw snapshot, with no discrepancies. It corrected the
explorer's outcome clocks, default profiles, missing-outcome denominators and
threshold labels, and made unexpected R comparison failures return a failing
process status.^[`evaluation/audit_2026_12_09.json`, `evaluation/audit_validity.py`,
`R/explorer/test_explorer.R` and `R/test_validity.R`.]

The defensible product today is an educational and retrospective analysis tool:
students, fans and analysts can explore why a small initial gap and an assumed rival
response matter, see real successes and failures, and distinguish model uncertainty
from simulated outcomes. A professional strategist could use it as an exploratory
benchmark, but the project has not demonstrated operational value, improved race
results, customer demand or a gain over existing team tools.

Before it can support live decisions, it needs a feature pipeline built entirely
from prior information, a model of whether and when the rival responds, validation
on genuinely new races, and comparison with alternative actions and race-long costs
(tyre inventory, traffic, safety-car risk and later stint length). Clean-machine
startup and observed user trials remain necessary: numerical and automated interface
checks alone do not establish usability. Human review of the report and completion
of the authors' AI-use account also remain outstanding.
