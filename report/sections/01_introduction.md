---
title: "The F1 Undercut Window"
subtitle: "DSC 355 final report (draft)"
author: "Sumit and Aiden"
date: "December 2026"
---

# Summary {-}

**The question.** In Formula 1, a car can try to pass the car ahead by making its pit
stop first and using its fresh tyres to come out in front. This is called an
*undercut*. We asked how often an undercut works, how far behind a car can be for it
to work, and how much it matters how quickly the rival answers with its own stop.

**What we did.** We used every race from 2018 to the 2026 Brazilian Grand Prix and
kept 922 clean cases in 151 races, in which two cars from different teams stopped
within three laps of each other in green, dry running. We fitted a statistical model
on the 2018 to 2023 races, used 2024 to choose its final form, and tested it once on
2025.

**What we found.**

- **The rule of thumb.** From 1 s behind, an undercut kept the place for three laps
  about half the time (46%) when the rival stopped one lap later. From 3 s behind, it
  worked about one time in eight (13%). The chance falls below 50% at a gap of 0.85 s
  and below 25% at 1.87 s. If the rival waits two or three laps, those points move
  out to 1.28 s and 2.63 s. These figures are for a plain pair (no car between the
  two, average pace and tyres), fitted on the 2018 to 2023 races.
- **For a typical pair the window is wider.** Averaged over the real training pairs,
  the 25% point is 2.08 s when the rival answers after one lap and 3.29 s when it
  waits two or three laps.
- **What changes it.** The window is wider when the chaser has been faster over the
  last few laps, when there are cars between the two, and when the rival waits longer.
  A slow pit stop narrows it quickly. A leader who answered within one lap lost the
  place about half as often as one who waited three laps.
- **Tested on unseen seasons.** On the locked 2025 test (114 pairs, 19 races), the
  full model was not clearly better than a simple curve that uses only the gap. Its
  log loss was 0.028 lower, but the 95% interval (from 0.078 lower to 0.020 higher)
  includes no difference. Both models predicted about 23% success against 16.7%
  observed, a difference the sample is too small to confirm. The 2026 season (44
  pairs) is described only.
- **Where it applies.** The results cover fully green, dry pit cycles in which the
  rival answers within three laps. In 56% of comparable training stops, the rival did
  not answer within three laps.

```{=openxml}
<w:p><w:r><w:br w:type="page"/></w:r></w:p>
```

# Introduction

An undercut is a way to pass a rival through the pit stops instead of on the track.
The car behind stops first, uses its new tyres for a fast lap, and hopes to be ahead
when the rival comes out of its own stop. At circuits where overtaking is hard, it is
one of the few ways to gain a place. In our data, a car that was still ahead three
laps after the stops was almost always still ahead two laps later.

The decision is difficult because three things work against each other: the time the
new tyres gain, the time lost driving through the pit lane, and the rival's response.
A strategist can see the gap on the timing screen. What they cannot see is how often a
gap of that size has actually been enough in the past, or how much a slow response
from the rival is worth. This report measures both.

**Who would use it.** The results are useful to several people on a race team.

- *The strategist before the race* can set the gaps at which an undercut is worth
  trying, separately for a rival likely to answer at once and one likely to wait.
- *The strategist during the race* can judge whether the car is close enough on a
  given lap, and whether recent pace or cars between the two make the window wider.
- *The team ahead* can see how much it costs to wait before answering a rival's stop.
- *The pit crew* can see how much a slow stop costs.
- *The analyst after the race* can tell a poor decision from bad luck. An undercut
  tried at a 13% chance that fails was a long shot. One tried at 60% that fails is
  worth a closer look.

**The research question.** **For a car a given number of seconds behind a rival, how
likely is an undercut to put it ahead and keep it ahead for three laps, and how does
that depend on how long the rival waits to respond?**

The answer is a curve that gives the chance of success at each starting gap. We call
it the *undercut window*, and we summarise it by the gaps at which the chance falls
below 50% and below 25%. The curve answers a "what if" question: it describes
undercuts in which the rival did respond, after one lap or after two or three, and
the cycle stayed fully green (section 3 lists every assumption). It shows what has
happened when teams chose to undercut. It does not prove what would happen if any car
tried, and it is a planning aid rather than a real-time tool.

**How the report is organised.** Section 2 describes the data, section 3 the method
and its assumptions, section 4 the findings, and section 5 the limits of the study.
Each section opens with a short summary in a shaded box. Section 6 explains how we
used AI tools. Appendix A gives the full technical detail, and Appendix B lists the
file behind every number and how to rebuild it. The project follows the revised
proposal (revision 3), and every analysis choice is recorded in a decision log.

## Key terms

| Term | Meaning |
| ------------------ | ------------------------------------------------------------ |
| Chaser and leader | The car behind and the car ahead at the end of the lap before the first of the two stops. |
| Gap | How far the chaser was behind the leader at that moment, in seconds. |
| Out-lap | The first lap after a pit stop. |
| Delay | How many laps after the chaser the rival stopped: one lap, or two to three laps. |
| Success | The chaser is ahead at the end of every lap from the later of the two out-laps through three more laps. We also say it "kept the place". |
| Common lap | The chaser's stop lap plus four. Judging every pair from this lap makes different delays fair to compare. |
| Window | The chance of success at each starting gap, summarised by the gaps at which it falls below 50% and 25%. |
| Plain pair | A pair with every other feature at its typical training value: no car between the two, equal tyre ages, and median recent pace and track temperature. |
| Gap-only curve | The simplest model, which uses the starting gap and nothing else. A richer model has to beat it to be worth using. |
| Log loss and Brier score | Two scores for probability forecasts. Lower is better. Log loss punishes confident misses the most. |
| Bootstrap | Repeating the analysis on many resampled sets of whole races, to see how much a result moves. |
| 95% interval | A range of plausible values. When the range for a difference includes zero, the data cannot rule out that there is no difference. |
