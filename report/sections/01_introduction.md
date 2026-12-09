---
title: "The F1 Undercut Window"
subtitle: "DSC 355 final report (draft)"
author: "Sumit and Aiden"
date: "December 2026"
---

# Summary {-}

**The question.** A car that pits before the rival ahead can use its fresh tyres to
come out in front: the *undercut*. We asked how often it works, from how far behind,
and how that depends on how quickly the rival answers with its own stop.

- **The rule of thumb.** From 1 s behind, an undercut kept the place for three laps
  about half the time (46%) when the rival stopped one lap later; from 3 s behind,
  about one time in eight (13%). The chance falls below 50% at a gap of 0.85 s and
  below 25% at 1.87 s. If the rival waits two or three laps, those points move out to
  1.28 s and 2.63 s. These are for a plain pair (no car between, average pace and
  tyres), fitted on the 2018 to 2023 races.
- **For a typical pair it is wider.** Averaged over the real training pairs, the 25%
  point is 2.08 s for a one-lap response and 3.29 s for two or three laps.
- **What moves it.** A chaser that has been faster in the last few laps, cars between
  the two, and a slower response all widen the window; a slow stop narrows it fast. A
  leader who answered within a lap lost the place about half as often as one who
  waited three laps.
- **Evaluated on later seasons.** On the recorded 2025 test (114 pairs, 19 races) the full
  model was not clearly better than a curve that uses the gap alone: log loss 0.028
  lower, 95% interval −0.078 to +0.020. Both predicted about 23% success against 16.7%
  observed. No race-aware calibration-error interval was saved. An earlier prototype
  had already exposed some 2025 outcomes before the freeze, so this is not a pristine
  untouched test. 2026 (44 pairs) is a description only; four core pairs use a
  circuit input learned from that same race.
- **Where it applies.** Fully green, dry cycles where the rival responds within three
  laps. A rival on the same stop cycle did not respond within three laps in 56% of
  training chaser stops.

```{=openxml}
<w:p><w:r><w:br w:type="page"/></w:r></w:p>
```

# Why this matters

An undercut is an attempt to pass a rival through the pit stops instead of on track.
The car behind stops first, uses its fresh tyres for a fast out-lap, and hopes to be
ahead when the rival comes out of its own stop. It is one of the few ways to gain a
place at a circuit where overtaking is hard, and in our data a place still held three
laps after the stops was almost always still held two laps later.

The call is hard because three things pull against each other: the time the fresh
tyres gain on the out-lap, the time lost driving through the pit lane, and the
rival's answer. A strategist can see the gap on the timing screen. What they cannot
see is how often a gap of that size has actually been enough, and how much a slower
answer from the rival is worth. That is what this report measures.

**Who would use it.**

- *The race strategist before the race*, to set the gaps at which an undercut is
  worth trying, separately for a rival who is likely to answer at once and one who is
  likely to wait.
- *A strategist exploring scenarios*, to study how the historical window varies with
  gap and response. Live use would require prospective inputs and further validation.
- *The team ahead*, to see how much it costs to wait before covering a rival's stop.
- *The pit crew*, to see how much a slow stop costs the call.
- *The performance analyst after the race*, to place a recorded outcome in context.
  A failure can occur at any predicted chance; one result cannot establish that a
  call was poor, and the model does not estimate the outcome of staying out.

**The research question.** **For a car a given number of seconds behind a rival, how
likely is the undercut to put it ahead and keep it ahead for three laps, and how does
that depend on how long the rival waits to respond?**

The answer is a probability curve over the starting gap, the *undercut window*,
together with the gaps at which the chance falls below 50% and 25%. The curve is a
what-if: it describes undercuts where the rival does respond, after one lap or after
two or three, and the cycle stays fully green (section 3 lists every assumption).
It shows what has happened when teams chose to undercut. It does not prove what would
happen if any car tried, and it is a planning aid, not a real-time tool.

**How to read this report.** Sections 1 to 5 are written for a strategist or analyst:
the data, the method in plain words, the findings with a guide for the pit wall, and
the limits. Each section opens with a short summary in plain terms. Section 6 says how
we used AI tools. Appendix A has the full technical detail, and Appendix B lists the
file behind every number and how to rebuild it. The project follows the revised
proposal (revision 3), and analysis choices are recorded in a decision
log.^[Proposal: `Proposal/F1_Undercut_Window_Proposal_v2.docx`. Decision log:
`DECISIONS.md`, entries D-001 to D-016.]

## Key terms

| Term | Meaning |
| ------------------ | ------------------------------------------------------------ |
| Chaser and leader | The car behind and the car ahead at the end of the lap before the first of the two stops. |
| Gap | How far the chaser was behind the leader at that moment, in seconds. |
| Out-lap | The first lap after a pit stop. |
| Delay | How many laps after the chaser the rival stopped: one lap, or two to three laps. |
| Success, or keeping the place | The chaser is ahead at the end of every lap from the later of the two out-laps through three more laps. |
| Common lap | The chaser's stop lap plus four. Judging every pair from this lap lets different delays be compared fairly. |
| Window | The chance of success at each starting gap, summarised by the gaps at which it falls below 50% and 25%. |
| Plain (median) pair | A pair with every other feature at its typical training value: no car between the two, equal tyre ages, and median recent pace and track temperature. |
| Gap-only curve | The simplest model, which uses the starting gap and nothing else. Every richer model has to beat it. |
| Log loss and Brier score | Two scores for probability forecasts. Lower is better, and log loss punishes confident misses hardest. |
| Bootstrap | Re-running the analysis on many resampled sets of whole races, to see how much a result moves. |
| 95% interval | A range of plausible values. When the range for a difference includes zero, the data cannot rule out no difference. |
| z | An estimate divided by its standard error. The further from zero, the stronger the evidence; values beyond about 2 in size are usually read as clear. |
