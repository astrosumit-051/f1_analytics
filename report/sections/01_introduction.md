---
title: "The F1 Undercut Window"
subtitle: "DSC 355 final report"
author: "Sumit and Aiden"
date: "December 2026"
---

# Summary {-}

In Formula 1, a car can try to pass the car ahead by pitting first and using its fresh
tyres to come out in front. This is called an *undercut*. We asked how often an
undercut works, from how far behind, and how much it matters how quickly the rival
answers with its own stop. We used 922 clean cases from 151 races (2018 to 2026),
fitted a model on 2018 to 2023, chose its final form on 2024, and tested it once on
2025.

- From 1 s behind, an undercut kept the place for three laps about half the time
  (46%) when the rival stopped one lap later. From 3 s behind, it worked about one
  time in eight (13%). If the rival waits two or three laps, the window widens: the
  chance falls below 25% at 2.63 s instead of 1.87 s.
- Only three inputs hold up when the model is tested on seasons it did not see: the
  gap, how long the rival waits, and the chaser's recent pace. A faster chaser has a
  wider window, and a slow pit stop narrows it quickly. The model's other five inputs
  are not confirmed. Cars between the two drivers is a side finding: two or more
  helped, but mostly from far back, so we do not use it to move the window.
- The full model is best read as a gap curve with a pace adjustment. On the training
  seasons, a model with only the gap, the delay and recent pace scored as well as the
  full model, and the full model's chances were too extreme.
- On the locked 2025 test, the full model was not clearly better than a simple curve
  that uses only the gap, and both predicted about 23% success against 16.7%
  observed. The sample is too small to confirm either difference.
- The results apply only to fully green, dry cycles in which the rival answers within
  three laps. In 56% of comparable training stops, the rival did not answer within
  three laps.

# Introduction

An undercut is a way to pass a rival through the pit stops instead of on the track.
The car behind stops first, uses its new tyres for a fast lap, and hopes to be ahead
when the rival comes out of its own stop. The decision is hard because three things
work against each other: the time the new tyres gain, the time lost in the pit lane,
and the rival's response. A strategist can see the gap on the timing screen, but not
how often a gap of that size has been enough in the past. This report measures that.

The results are useful to a race strategist setting target gaps before or during a
race, to the team ahead deciding how quickly to answer a rival's stop, and to an
analyst judging after the race whether a failed undercut was a poor decision or bad
luck. An undercut tried at a 13% chance that fails was a long shot; one tried at 60%
that fails is worth a closer look.

**Research question.** **For a car a given number of seconds behind a rival, how likely
is an undercut to put it ahead and keep it ahead for three laps, and how does that
depend on how long the rival waits to respond?**

The answer is a curve that gives the chance of success at each starting gap, which we
call the *undercut window*. We summarise it by the gaps at which the chance falls
below 50% and below 25%. It describes what happened when teams chose to undercut, not
what would happen if any car tried.

| Term | Meaning |
| ------------------ | ------------------------------------------------------------ |
| Chaser and leader | The car behind and the car ahead at the end of the lap before the first stop. |
| Gap | How far the chaser was behind the leader at that moment, in seconds. |
| Delay | How many laps after the chaser the rival stopped: one lap, or two to three laps. |
| Success | The chaser is ahead at the end of every lap from the later of the two out-laps (the first lap after a stop) through three more laps. |
| Common lap | The chaser's stop lap plus four. Judging every pair from this lap makes different delays fair to compare. |
| Plain pair | A pair with no car between the two, equal tyre ages, and median recent pace and track temperature. |
| Gap-only curve | The simplest model, which uses only the starting gap. A richer model has to beat it. |
| Log loss | A score for probability forecasts. Lower is better. |
| 95% interval | A range of plausible values. If the range for a difference includes zero, the data cannot rule out no difference. |

Table: Key terms.
