# Limitations

- **Chosen, not assigned.** Every observed undercut was chosen by a team that
  expected it to work, and the rival chose its delay. Effects of gap and delay are
  associations within this cohort, not causal effects.
- **A conditional window.** The curve assumes the rival responds within three laps
  and the cycle stays green and dry through the follow-up (section 3). A rival on the
  same stop cycle did not respond within three laps in 56% of training chaser stops,
  so the window describes the subset of undercut attempts where it did.
- **Small held-out seasons.** 2024 has 139 scored pairs in 18 races and chose the
  model. 2025 has 114 scored pairs in 19 races: the observed 16.7% has a 95% Wilson
  interval of 10.9% to 24.6%, and the over-prediction (about 26.7 expected successes
  against 19, z about -1.7 before allowing for races) is suggestive, not established.
  The partial 2026 season has 44 scored pairs in 12 races (7.9% to 29.4%). The 2025
  log-loss interval has a half-width of about 0.05, so it could not have confirmed a
  gain of the size the training seasons predict (about 0.025, section 5).
- **Model size.** The final model has 13 fixed effects for 108 training successes,
  more than the proposal's target of about ten. Track temperature entered on a 2024
  gain inside the noise, and its sign (hotter track, lower chance; z = -1.3 in
  training) runs against the usual tyre warm-up story, so it is a predictive term,
  not an effect.
- **Lap-boundary outcomes.** Passes and re-passes within a lap are invisible.
- **Missing outcomes.** 152 core pairs lack a three-lap outcome (91 in training; 26,
  16 and 19 in 2024 to 2026). The main causes are laps deleted for track limits (56),
  safety cars, VSCs and red flags (37) and local yellows (35); retirements (12),
  further stops (11) and rain (1) are rare (`analysis/sensitivity/output/missing_h3_by_split.csv`).
  A deleted lap still has a valid line-crossing time, but the pipeline treats it as
  missing timing, which also keeps 114 otherwise eligible pairs out of the cohort; in
  training those pairs were ahead at the later out-lap about as often as core pairs
  (24% against 26%), so the rule costs precision rather than adding bias. It is the
  first rule we would change. Also, 73 of the 91 missing training outcomes belong to
  chasers already behind at the later out-lap, who have failed whatever happens next.
  Leaving all missing outcomes out gives a training success rate of 22.8%; a two-part
  estimate that uses those known failures gives 21.9%, and recoding them as failures
  gives 19.8% (`train_missing_outcomes.csv`). The effect is about one point, and the
  frozen results keep the rule fixed in advance.
- **Fully green cycles only.** A local yellow anywhere in the window excludes a pair
  (192 pairs), and in training those cycles had nearly double the immediate success
  (section 6). The window applies to fully green cycles, which is narrower than "no
  safety car".
- **Missing context.** Setup, fuel load and tyre temperature are not in the data.
  Recent pace is missing for about 3% of core pairs and is filled with the training
  median.
- **Projected traffic.** Rejoin traffic is projected at the reference lap from the
  circuit's full pit-lane median (D-006). On training core pairs the projection
  correlates 0.06 with the traffic actually met at the end of the out-lap, and no
  assumed pit loss 2 to 10 s shorter lifts that above 0.18
  (`analysis/sensitivity/output/traffic_proxy.csv`). The proxy does not track real
  traffic, so its near-zero coefficient says nothing about whether traffic matters.
- **Extrapolation.** Linear terms are not capped. The two most confident held-out
  predictions both failed: 81% in 2025 and 97.8% in 2026 (bin 5 of each season's
  `calibration.csv`). The 2026 pair's tyre-age difference of -33 laps is 10.6 training
  standard deviations from the mean and outside the training range of -25 to +24
  (`feature_support.csv`). Future work should clip features to the training range.
- **Holdout exposure.** A separate companion prototype (PR #26) computed 2025
  scores before the model freeze. It used a different model and none of its numbers
  enter this report. It is recorded in `DECISIONS.md` (D-011).
- **One sign-off on the freeze.** The project rules ask both partners to approve the
  model freeze before the 2025 test. Aiden was unable to review it, so Sumit signed
  off the freeze and the single run alone (D-013), and the 2026 check too (D-014).
  The model, inputs and test code were pinned by hash before the run and the run was
  not repeated. As far as the project record shows, Aiden has not reviewed the final
  model choice (D-010), the freeze, either held-out run, or the entries that closed
  the decision log (D-015, D-016).
