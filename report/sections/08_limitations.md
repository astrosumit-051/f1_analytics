# Limitations

- **Chosen, not assigned.** Teams chose when to undercut and rivals chose their
  delay, so the results are associations, not proof of what any undercut would do.
- **A narrow slice of races.** The window covers only green, dry cycles between cars
  of different teams up to 6 s apart, in which the rival answered one to three laps
  later. That was 35% of comparable stops; in 56% the rival did not answer within
  three laps. Passes and re-passes within a lap are not seen.
- **Missing outcomes.** Setting aside interrupted follow-ups flatters undercuts by up
  to about 3 points (Section 2.5), and laps deleted for track limits remove 114
  otherwise usable pairs.
- **Model size and form.** With 13 fixed coefficients for 108 successes (the
  proposal aimed at about ten), the model's chances are too extreme, and its
  straight-line terms can be pushed to combinations no past race had (Section 6.3).
- **Undercuts got harder.** Success fell from about 26% in 2018 to 2021 to 16.7% in
  2025, but the model pools all seasons, so its window is probably too wide for
  current cars.
- **Small test seasons.** The 2025 test (114 pairs, 19 races) and 2026 (44 pairs, 12
  races) are too small to confirm a small gain or the 2025 over-prediction, and an
  early prototype had looked at some 2025 results before the freeze.
- **Missing and weak measures.** Car setup, fuel load and tyre temperature are not in
  the data, and the projected traffic at the rejoin barely matches the traffic
  actually met.
- **Circuit inputs.** A circuit with no race in 2018 to 2023 takes its pit-lane time
  from its first later race, which was not known before that race. This affects 4
  pairs at Sepang in 2026 and no 2025 pair. The season-by-season check also used
  circuit averages built from all six training seasons.

# Conclusion

**What went well.** We built every pit-cycle pair from raw lap data with code that
reproduces the original export and rechecks against the raw laps without a single
disagreement. We fixed our rules before looking at results: the season split, the
selection rule on 2024 and a single run on 2025. When the model looked too good in
our own app, we tested it on the training seasons, found where it breaks down, and
changed what we claim rather than changing the tested model. The whole analysis runs
in both Python and R with matching numbers.

**What we hoped to show, and what we showed.** We hoped to give a strategist a clear
target gap for an undercut and to show which race conditions move it. The first part
holds: the chance falls from about one in two at 1 s to one in eight at 3 s, a rival
who waits two or three laps moves the one-in-four point out by about 0.8 s, and a
faster chaser can try from further back. The second part only partly holds. Beyond
the gap, the delay and recent pace, the data cannot confirm the other inputs, and on
the 2025 test the full model was not clearly better than the gap alone.

**What we would improve with more time.**

1. Model whether the rival answers at all, so the window covers the whole pit
   decision.
2. Fit a smaller model (the gap, the delay and recent pace), test whether cars
   between or the chaser's race position adds anything to it, and allow for the
   change over seasons.
3. Build the circuit inputs only from races before each prediction, and keep the 114
   pairs lost to deleted laps.
4. Measure rejoin traffic instead of projecting it.
5. Test on a full season under the 2026 rules, since the 2025 test cannot be repeated,
   and try the dashboard with real users.

[Sumit and Aiden: this conclusion is drafted from the results. Rewrite it in your own
words where your view differs, especially what you wish you had more time for.]{.mark}
