---
title: "The F1 Undercut Window"
subtitle: "DSC 355 final report (draft)"
author: "Sumit and Aiden"
date: "December 2026"
---

# Summary {-}

- **The window.** Fitted on the 2018 to 2023 training races, the final model gives an
  undercut against a rival who responds one lap later a 46% chance of keeping the
  place for three laps from 1 s behind, and 13% from 3 s behind, for a pair with every
  other feature at its median. The chance falls below 50% at a gap of 0.85 s and below
  25% at 1.87 s. If the rival
  waits two or three laps, those gaps move out to 1.28 s and 2.63 s.
- **For a typical pair it is wider.** Averaged over the real training pairs, the 25%
  gap is 2.08 s for a one-lap response and 3.29 s for two or three laps.
- **What moves it.** The chaser's recent pace, the number of cars between the two
  drivers and the rival's delay move the window clearly. The shifts from the other
  features are too small or too uncertain for these data to confirm.
- **Held-out seasons.** On the locked 2025 test (114 pairs, 19 races) the final model
  was not clearly better than a curve that uses the gap alone: its log loss was 0.028
  lower, with a 95% interval of −0.078 to +0.020. That is about the gain the training
  seasons predicted, and too small for a test of this size to confirm. Both models
  predicted about 23% success against 16.7% observed, a gap the sample cannot
  establish. The partial 2026 season (44 pairs) is a description, not a second test.
- **Scope.** The window covers cycles where the rival responds within three laps and
  every lap stays green. A rival on the same stop cycle did not respond within three
  laps in 56% of training chaser stops.

```{=openxml}
<w:p><w:r><w:br w:type="page"/></w:r></w:p>
```

# Introduction

An undercut is an attempt to pass a rival through the pit stops. The car behind stops
first, uses its fresh tyres for a fast out-lap, and hopes to be ahead when the rival
comes out of its own stop. Pit walls make this call in seconds. We ask a narrow
question that the data can answer: **for a car a given number of seconds behind a
rival, how likely is the undercut to put it ahead and keep it ahead for three laps,
and how does that depend on how long the rival waits to respond?**

The answer is a probability curve over the starting gap, the *undercut window*,
together with the gaps at which the chance falls below 50% and 25%. The curve is a
what-if. It describes undercuts where the rival does respond, after one lap or after
two or three, and the cycle stays fully green (section 3 states this exactly).

The analysis combines a statistical model with plain checks against what actually
happened on track. Each technical section opens with a short summary in plain terms;
the details, and the file behind every number, follow underneath.

The project follows the revised proposal (revision 3). Analysis choices are recorded
in a decision log, and every number in this report comes from a file committed to the
project repository; the footnotes name those files.^[Proposal:
`Proposal/F1_Undercut_Window_Proposal_v2.docx`. Decision log: `DECISIONS.md`, entries
D-001 to D-016.]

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
| Log loss and Brier score | Two scores for probability forecasts. Lower is better, and log loss punishes confident misses hardest. |
| Bootstrap | Re-running the analysis on many resampled sets of whole races, to see how much a result moves. |
| 95% interval | A range of plausible values. When the range for a difference includes zero, the data cannot rule out no difference. |
| z | An estimate divided by its standard error. The further from zero, the stronger the evidence; values beyond about 2 in size are usually read as clear. |
