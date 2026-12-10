# Data

## Source

The data are a snapshot taken on November 12, 2026 with our own Google Colab notebook.
The notebook lists every completed Grand Prix from the Jolpica F1 results API and
loads each race's lap timing from the public TracingInsights archive (read with the
Python package tif1, version 0.11.3), which publishes lap data in the FastF1 format.
The snapshot holds 213,132 driver laps from 193 Grands Prix (2018 to the 2026
Brazilian Grand Prix) and 6,767 pit stops matched to laps, with each lap's time,
line-crossing time, position, track status, tyre compound, tyre age and weather. [Check: confirm this source description against the
notebook, and add the archive's web address if the course requires it.]{.mark}

Seasons before 2018 were left out because the public data for them have no tyre
compound, tyre age, track status or rain information, so a clean pit cycle cannot be
identified.

## Pairs and filters

The unit of analysis is a *pair*: two drivers in the same race whose pit stops are no
more than three laps apart, with no other stop by either of them in between. The car
behind at the end of the reference lap is the chaser, whichever stopped first. One
stop can appear in several pairs, once for each nearby rival. As a check on this code,
we rebuilt the 354 pit battles in the notebook's original export: all 354 matched.

A pair is kept only if it passes every filter below. Each removes a situation that
the gap cannot describe fairly.

1. **Different teams.** A team plans both cars' stops together, so teammates are not
   rivals in the usual sense (393 of 3,157 clean pairs were teammates).
2. **The leader stopped one to three laps after the chaser.** This is what makes it an
   undercut. Same-lap stops and pairs where the leader stopped first are kept only as
   comparison groups.
3. **A starting gap above 0 s and no more than 6 s.** Larger gaps almost never
   produce a pass.
4. **A clean cycle.** Every lap from the reference lap to the later out-lap must be
   green (no safety car, virtual safety car, red flag or local yellow), dry (no rain,
   dry compounds on both cars) and fully timed (no missing or deleted lap times), with
   no extra stop. Problems after that point do not remove the pair; they make its
   outcome missing (Section 2.5).

Of 1,558 pairs that meet the first three conditions, 636 fail the clean-cycle check
(Table 2). That leaves **922 pairs in 151 races**.

| Reason for exclusion | Pairs |
| ---------------------------------------------- | ------ |
| Local yellow flag only | 192 |
| Safety car, virtual safety car or red flag | 217 |
| A lap time deleted for track limits | 114 |
| Rain | 55 |
| Non-dry tyre compound | 47 |
| Incomplete laps | 11 |
| **Total excluded** | **636** |

Table: Table 2. Pairs removed by the clean-cycle filter.

## Seasons and how each is used

The pairs were split by season before any model was fitted (Table 3). A split by
season tests what a team would need: a model built on past seasons, used on a later
one. A random split would put pairs from the same race on both sides, and they share
track, weather and tyres, so the test would look better than it should.

| Seasons | Pairs | Races | Use |
| -------------- | -------- | -------- | ------------------------------------------------ |
| 2018 to 2023 | 564 | 98 | Training: fit and study the window |
| 2024 | 165 | 19 | Choosing the final model |
| 2025 | 130 | 20 | Locked test, used once |
| 2026 | 63 | 14 | Description only (new car regulations) |

Table: Table 3. The pairs and how each season is used.

## Measuring success

Being ahead just after both stops is not enough, because a car on cold tyres can be
passed again. A pair counts as a **success** only if the chaser is ahead at the end of
every lap from the later of the two out-laps through three more laps, judged from the
line-crossing times. Figure 1 shows one real cycle and how it is scored.

![Figure 1. One training pit cycle, the 2021 United States Grand Prix. Verstappen (VER) was 0.9 s behind Hamilton (HAM), stopped on lap 10, and Hamilton stopped three laps later. The line is Verstappen's lead at each lap end: it drops by the cost of his stop, recovers on new tyres, and jumps above zero when Hamilton stops. He stayed ahead from the common lap (14) to lap 17, so the undercut counts as a success.](../R/output/figures/report_replay_cycle.png){width=5.8in}

**A second clock, the common lap.** The later out-lap comes sooner when the leader
answers after one lap than after three, so the two delays would be judged at
different points in the race. To compare delays fairly, every pair is also judged from
the chaser's stop lap plus four. The window results use this common-lap outcome; the
headline success rates and the 2025 test use the first clock. Their training counts
differ (449 against 473 complete outcomes), so we do not mix them.

## Missing outcomes

If the follow-up laps are interrupted (another stop, a yellow flag, a safety car,
rain, a retirement or a missing lap time), the outcome is set aside, never counted as
a failure. On the first clock, 152 of the 922 pairs have no outcome: 91 in training,
26 in 2024, 16 in 2025 and 19 in 2026. Deleted lap times (56) and yellow flags or
safety cars (72) cause most of them.

This choice matters. In training, 108 of the 473 complete pairs kept the place
(22.8%). But 73 of the 91 missing pairs were already behind at the first check and
could not have succeeded. Counting them as failures gives 19.8%; a two-part estimate
gives 21.9%. Whatever happened to the other 18, the training rate lies between 19.1%
and 22.3%. Setting missing outcomes aside therefore flatters undercuts by up to about
3 points.

## When the rival does not answer

Often the leader does not answer within three laps. Among 1,761 clean training stops
in 111 races with a rival from another team up to 6 s ahead on the same stop cycle,
the rival stopped on the same lap in 9% of cases, one lap later in 18%, two or three
laps later in 17%, and not within three laps in 56%. The window describes only the
35% of cases in which the rival answered one to three laps later.
