---
title: "The F1 Undercut Window"
subtitle: "DSC 355 Final Project"
author: "Aiden Hansen and Sumit Sah"
date: "December 11, 2026"
---

# Summary {-}

In Formula 1, a driver can try to pass the car ahead by pitting first and using fresh
tyres to come out in front. This is called an *undercut*. We asked how often an
undercut works, from how far behind, and how much it depends on how quickly the rival
makes its own stop. We used 922 clean cases from 151 races (2018 to 2026). We built
the model on 2018 to 2023, chose its final form using 2024, and tested it once on
2025.

- From 1 s behind, an undercut kept the place for three laps about half the time
  (46%) when the rival stopped one lap later. From 3 s behind, it worked about one
  time in eight (13%). When the rival waited two or three laps, the chance stayed
  above one in four out to 2.63 s instead of 1.87 s.
- Only three things clearly matter on seasons the model did not see: the gap, how
  long the rival waits, and how fast the chasing car has been lately. A faster car
  can try from further back. The other factors in the model are not confirmed.
- In the one-time test on 2025, the full model was not clearly better than a simple
  curve that uses only the gap. Both expected about 23% of undercuts to work; 16.7%
  did.
- The results only apply to dry races with no safety car, where the rival stopped
  within three laps. In 56% of similar stops, the rival did not stop within three
  laps.
- The main product is an R Shiny dashboard. A strategist or analyst sets a gap and
  how the rival responds, and reads the chance of success with the evidence behind
  it.

# Introduction

## The question

How well does an undercut really work? A strategist on the pit wall can see the gap
to the car ahead on the timing screen. What they cannot see is how often a gap of that
size has been enough in the past. This project turns the gap into that number.

**Research question.** **If a car is a given number of seconds behind a rival, how
likely is an undercut to put it ahead and keep it ahead for three laps, and how does
that depend on how long the rival waits before stopping?**

The answer is a curve that gives the chance of success at each gap. We call it the
*undercut window*. We sum it up by two gaps: where the chance drops below 50% (even
odds) and where it drops below 25% (one in four). The curve describes what happened
when teams chose to undercut. It does not say what would happen if any car tried.

## What an undercut is and why it is hard to judge

A pit stop costs time: the car slows down in the pit lane, gets new tyres and goes
back on track. In an undercut, the car behind (the *chaser*) stops first. For the next
lap or more it runs on new tyres while the car ahead (the *rival*) is still on old,
slower tyres. If the chaser gains more time than the gap it started with, it is in
front when the rival comes out of its own stop.

Three things work against each other. New tyres gain time, but the stop loses time,
and a slow stop can wipe out the gain. New tyres also need a lap to warm up, and the
chaser may come out behind slower cars. Finally, the rival decides when to respond.
If it stops the very next lap, the chaser has only one lap of advantage; if it waits
two or three laps, the chaser has more. The gap alone does not capture these, so we
also include how long the rival waits and the race situation.

## Who would use this and why

- **The strategist of the car behind** can set target gaps: how close the car needs to
  be before an undercut is worth trying, and how much closer if the rival usually
  responds straight away.
- **The strategist of the car ahead** can see how exposed the car is, and that
  stopping quickly in response protects the place better than waiting (Section 5.3).
- **An analyst after the race** can judge a decision by its chance at the time, not by
  how it turned out. An undercut tried at 13% that fails was a long shot; one tried at
  60% that fails is worth a closer look.
- **Fans and students** can explore the same questions in the dashboard.

The window does not say whether pitting beats staying out over the whole race. It
does not value tyre life later on, a possible safety car or the points at stake. It
answers one narrower question: when a team tried an undercut and the rival responded,
how often did it work?

## Key terms

| Term | Meaning in this report |
| ------------------ | ------------------------------------------------------------ |
| Chaser and rival | The car behind and the car ahead just before the first stop. The rival is the car being undercut, not necessarily the race leader. |
| Decision lap | The lap before the first of the two stops. Everything the model uses is measured at the end of this lap, when the team decides. |
| Gap | How many seconds the chaser crossed the line after the rival at the end of the decision lap, as shown on the timing screen. |
| Rival's wait | How many laps after the chaser the rival stopped: one lap, or two to three laps (grouped together). |
| Success | The chaser is ahead at the end of every lap from the first lap after both stops through three more laps. |
| Typical pair | A made-up pair where every factor except the gap is at its usual training value: no car between the two, equal tyre ages, no cars expected at the pit exit, and typical recent pace, pit-lane time, overtaking difficulty and track temperature. |
| Gap-only curve | The simplest model, which uses only the gap. A bigger model has to do better than this to be worth it. |
| 95% range | A range of plausible values given the data. If the range for a difference includes zero, the data cannot rule out that there is no difference. |

Table: Table 1. Key terms.
