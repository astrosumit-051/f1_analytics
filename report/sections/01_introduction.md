---
title: "The F1 Undercut Window"
subtitle: "DSC 355 Final Project"
author: "Aiden Hansen and Sumit Sah"
date: "December 11, 2026"
---

# Summary {-}

In Formula 1, a car can try to pass the car ahead by pitting first and using its
fresh tyres to come out in front: an *undercut*. We asked how often an undercut works,
from how far behind, and how much it depends on how quickly the rival answers with its
own stop. We used 922 clean cases from 151 races (2018 to 2026), fitted a model on
2018 to 2023, chose its final form on 2024, and tested it once on 2025.

- From 1 s behind, an undercut kept the place for three laps about half the time
  (46%) when the rival stopped one lap later. From 3 s behind, it worked about one
  time in eight (13%). If the rival waited two or three laps, the chance fell below
  25% at 2.63 s instead of 1.87 s.
- Only three inputs hold up on seasons the model did not see: the gap, how long the
  rival waits, and the chaser's recent pace. A faster chaser has a wider window. The
  model's other inputs are not confirmed.
- On the locked 2025 test, the full model was not clearly better than a curve that
  uses only the gap. Both predicted about 23% success against 16.7% observed.
- The results apply only to green, dry pit cycles in which the rival answered within
  three laps. In 56% of comparable stops, the rival did not answer within three laps.
- The main deliverable is an R Shiny dashboard in which a strategist or analyst sets
  a gap and a rival response and reads the chance, with the evidence behind it.

# Introduction

## The question

How effective is an undercut, really? A strategist on the pit wall can see the gap to
the car ahead on the timing screen, but not how often a gap of that size has been
enough in the past. This project turns the gap into that number.

**Research question.** **For a car a given number of seconds behind a rival, how likely
is an undercut to put it ahead and keep it ahead for three laps, and how does that
depend on how long the rival waits to respond?**

The answer is a curve that gives the chance of success at each starting gap, which we
call the *undercut window*. We summarise it by the gaps at which the chance falls
below 50% and below 25%. It describes what happened when teams chose to undercut, not
what would happen if any car tried.

## What an undercut is and why it is hard to judge

A pit stop costs time: the car slows to enter the pit lane, stops for new tyres and
rejoins the track. In an undercut, the car behind (the *chaser*) stops first. For the
next lap or more it runs on new tyres while the car ahead (the *leader*, or rival) is
still on old, slower ones. If the chaser gains more time than the gap it started
with, it is ahead when the leader comes out of its own stop.

Three things work against each other. New tyres gain time, but the stop loses time,
and a slow stop can wipe out the gain. New tyres also need a lap to warm up, and the
chaser may rejoin behind slower cars. Finally, the leader decides when to answer: an
immediate stop gives the chaser one lap of advantage, while waiting two or three laps
gives it more. The gap alone does not capture these, so we also model the rival's
delay and the race situation.

## Who would use this and why

- **The strategist of the car behind** can set target gaps: how close the car needs to
  be before an undercut is worth trying, and how much tighter that gets if the rival
  usually answers at once.
- **The strategist of the car ahead** can see how exposed the car is, and that
  answering quickly protects the place better than waiting (Section 5.3).
- **The analyst after the race** can judge a call by its chance at the time, not by
  its result. An undercut tried at 13% that fails was a long shot; one tried at 60%
  that fails is worth a closer look.
- **Fans and students** can explore the same questions in the dashboard.

The window does not say whether pitting beats staying out over the whole race, and
it does not value later tyre life, a possible safety car or the points at stake. It
answers one narrower question: given an undercut and a rival response, how often did
it work?

## Key terms

| Term | Meaning in this report |
| ------------------ | ------------------------------------------------------------ |
| Chaser and leader | The car behind and the car ahead at the end of the reference lap. The leader is the rival in this pair, not necessarily the race leader. |
| Reference lap | The lap before the first of the two stops. Every model input is measured at the end of this lap, when the decision is made. |
| Gap | The chaser's line-crossing time minus the leader's at the end of the reference lap, in seconds. |
| Delay | How many laps after the chaser the leader stopped: one lap, or two to three laps (pooled). |
| Success | The chaser is ahead at the end of every lap from the later of the two out-laps (the first lap after a stop) through three more laps. |
| Common lap | The chaser's stop lap plus four, used to compare different delays fairly (Section 2.4). |
| Plain pair | A pair with every input at its training median: no car between the two, equal tyre ages, no projected traffic at the rejoin, and typical recent pace, pit-lane time, overtaking difficulty and track temperature. |
| Gap-only curve | The simplest model, which uses only the starting gap. A richer model has to beat it. |
| 95% interval | A range of plausible values. If the range for a difference includes zero, the data cannot rule out no difference. |

Table: Table 1. Key terms.
