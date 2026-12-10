# Limitations and next steps

- **Chosen, not assigned.** Teams chose when to undercut and rivals chose their delay,
  so the results are associations, not proof of what any undercut would do.
- **Only cycles where the rival answered.** In 56% of comparable stops the rival did
  not answer within three laps, and the window says nothing about those.
- **Only fully green, dry cycles.** Cycles with a local yellow flag, a safety car or
  rain are excluded.
- **Small test seasons.** The 2025 test (114 pairs, 19 races) and 2026 (44 pairs, 12
  races) are too small to confirm a small gain or the 2025 over-prediction.
- **Missing information.** Car setup, fuel load and tyre temperature are not in the
  data, and the projected traffic at the rejoin barely matches the traffic actually
  met.
- **Unusual cases.** The two most confident held-out predictions both failed (81% in
  2025 and 97.8% in 2026). The 2026 pair had a tyre-age difference outside anything
  seen in training.
- **Model size.** The final model has 13 fixed effects for 108 training successes,
  more than the proposal's target of about ten. A model with only the gap, the delay
  and recent pace did as well on left-out seasons, and the final model's chances were
  too extreme (calibration slope 0.74).
- **Straight-line effects.** Every input except the gap shifts the chance by a fixed
  amount per unit. For cars between, this misses a step at two cars and gives
  impossible answers for many cars at a small gap, so the explorer no longer offers it
  as a control. Other inputs can also be pushed to combinations no past race had. The
  explorer and the Pit Wall Assistant flag these.
- **Undercuts got harder.** Success fell from about 26% in 2018 to 2021 to 18% in 2023
  and 16.7% in 2025. The model pools all seasons, so its window is probably somewhat
  too wide for current cars.
- **Circuit inputs.** A circuit with no race in 2018 to 2023 takes its pit-lane time
  from its first later race, which was not known before that race. This affects 4
  core pairs at Sepang in 2026 and no 2025 pair. The season-by-season check on the
  training data also used circuit averages built from all six training seasons.
- **Deleted laps.** Laps deleted for track limits count as missing timing, which
  removes 114 usable pairs.

**Next steps.** Model whether the rival answers at all, so the window can be combined
with that chance; keep the 114 pairs with deleted laps; fit a smaller model (the gap,
the delay and recent pace), test whether cars between or the chaser's race position
adds anything to it, and allow for the change over seasons; and test it on a full season under the 2026 rules, since the
2025 test cannot be repeated.
