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
  That is enough to check that the forecasts are in the right range, but not enough to confirm
  a small gain over the gap-only curve or to establish the 2025 over-prediction.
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
4. Clip every feature to the range seen in training, so that extreme cases cannot
   produce extreme predictions.
5. Re-test the window on a full season under the 2026 rules before using it there.
6. Test the car race-pace term (extension 8) on a season it has not seen before adding
   it to the model. On the training seasons it helps a little, within the noise.
