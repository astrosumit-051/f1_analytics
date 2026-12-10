# Limitations

- **Teams chose, so this is not an experiment.** Teams chose when to undercut and
  rivals chose when to respond, so the results show what tends to go together, not
  proof of what any undercut would do.
- **A narrow slice of races.** The window covers only dry stops with no safety car or
  flags, between cars of different teams up to 6 s apart, where the rival stopped one
  to three laps later. That was 35% of comparable stops; in 56% the rival did not stop within
  three laps. Passes and re-passes within a lap are not seen.
- **Unknown results.** Setting aside pairs whose follow-up laps were interrupted makes
  undercuts look up to about 3 points better (Section 2.5), and laps deleted for track limits remove 114
  otherwise usable pairs.
- **Model size and shape.** With 13 weights for 108 successes (the proposal aimed at
  about ten successes per weight), the model's chances are too extreme, and it can be
  pushed to combinations no past race had (Section 6.3).
- **Undercuts got harder.** Success fell from about 26% in 2018 to 2021 to 16.7% in
  2025, but the model treats all seasons alike, so its window is probably too wide for
  current cars.
- **Small test seasons.** The 2025 test (114 pairs, 19 races) and 2026 (44 pairs, 12
  races) are too small to confirm a small gain or the 2025 over-prediction, and an
  early prototype had looked at some 2025 results before the model was locked.
- **Missing and weak measures.** Car setup, fuel load and tyre temperature are not in
  the data, and the guess of cars at the pit exit barely matches the traffic
  actually met.
- **Track factors.** A track with no race in 2018 to 2023 takes its pit-lane time
  from its first later race, which could not have been known before that race. This affects 4
  pairs at Sepang in 2026 and no 2025 pair. The leave-one-season-out check also used
  track averages built from all six training seasons.

# Conclusion

**What went well.** We built every pair from raw lap data with code that
reproduces the original export and rechecks against the raw laps without a single
disagreement. We fixed our rules before looking at results: the season split, the
rule for choosing the model on 2024, and a single run on 2025. When the model looked too good in
our own app, we tested it on the training seasons, found where it breaks down, and
changed what we claim rather than changing the model we had tested. The whole analysis runs
in both Python and R with matching numbers.

**What we hoped to show, and what we showed.** We hoped to give a strategist a clear
target gap for an undercut and to show which race conditions move it. The first part
holds: the chance falls from about one in two at 1 s to one in eight at 3 s, a rival
that waits two or three laps moves the one-in-four point out by about 0.8 s, and a
faster chaser can try from further back. The second part only partly holds. Beyond
the gap, the rival's wait and recent pace, the data cannot confirm the other factors, and on
the 2025 test the full model was not clearly better than the gap alone.

**What we would improve with more time.**

1. Model whether the rival responds at all, so the window covers the whole pit
   decision.
2. Fit a smaller model (the gap, the rival's wait and recent pace), test whether cars
   between or the chaser's race position adds anything to it, and allow for
   undercuts getting harder over the seasons.
3. Build the track factors only from races before each prediction, and keep the 114
   pairs lost to deleted laps.
4. Measure traffic at the pit exit instead of guessing it.
5. Test on a full season under the 2026 rules, since the 2025 test cannot be repeated,
   and try the dashboard with real users.

[Sumit and Aiden: this conclusion is drafted from the results. Rewrite it in your own
words where your view differs, especially what you wish you had more time for.]{.mark}
