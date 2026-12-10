# Data

## Source

The data are a snapshot taken on November 12, 2026 with our own Google Colab notebook.
The notebook lists every completed Grand Prix from the Jolpica F1 results website and
downloads each race's lap timing from the public TracingInsights archive (read with
the Python package tif1, version 0.11.3), which publishes lap data in the same format
as the FastF1 package. The snapshot holds 213,132 laps by individual drivers from 193
Grands Prix (2018 to the 2026 Brazilian Grand Prix) and 6,767 pit stops linked to
their laps. For each lap it records the lap time, when the car crossed the line, its
position, flags and safety cars, the tyre type, how old the tyres were and the
weather. [Check: confirm this source description against the notebook, and add the
archive's web address if the course requires it.]{.mark}

We left out seasons before 2018 because the public data for them do not record tyre
type, tyre age, flags or rain, so we cannot tell whether a pit stop happened in clean
conditions.

## Pairs and filters

Each case we study is a *pair*: two drivers in the same race whose pit stops were no
more than three laps apart, with no other stop by either of them in between. The car
behind at the end of the decision lap is the chaser, whichever car stopped first. One
stop can appear in several pairs, once for each nearby rival. To check our code, we
rebuilt the 354 pit battles in the notebook's original export: all 354 matched.

A pair is kept only if it passes all four filters below. Each one removes a situation
where the gap does not mean the same thing.

1. **Different teams.** A team plans both of its cars' stops together, so teammates
   are not really racing each other here (393 of 3,157 clean pairs were teammates).
2. **The rival stopped one to three laps after the chaser.** This is what makes it an
   undercut. Pairs that stopped on the same lap, or where the rival stopped first, are
   kept only to compare against.
3. **A gap above 0 s and no more than 6 s.** From further back an undercut almost
   never works.
4. **A clean stop period.** Every lap from the decision lap to the first lap after
   both stops must be under green flags (no safety car, virtual safety car, red flag
   or local yellow flag), dry (no rain, and both cars on tyres recorded as dry-weather tyres) and fully timed (no
   missing lap times and no times deleted for track limits), with no extra stop.
   Problems after that point do not remove the pair; they leave its result unknown
   (Section 2.5).

Of 1,558 pairs that pass the first three filters, 636 fail the clean-period check
(Table 2). That leaves **922 pairs in 151 races**.

| Reason for removal | Pairs |
| ---------------------------------------------- | ------ |
| Local yellow flag only | 192 |
| Safety car, virtual safety car or red flag | 217 |
| A lap time deleted for track limits | 114 |
| Rain | 55 |
| Tyres not recorded as dry-weather tyres | 47 |
| Incomplete laps | 11 |
| **Total removed** | **636** |

Table: Table 2. Pairs removed by the clean-period filter.

## Seasons and how each is used

We split the pairs by season before building any model (Table 3). Splitting by season
copies how a team would use the model: build it on past seasons and use it in a later
one. A random split would put pairs from the same race on both sides, and those pairs
share the track, weather and tyres, so the test would look better than it should.

| Seasons | Pairs | Races | Use |
| -------------- | -------- | -------- | ------------------------------------------------ |
| 2018 to 2023 | 564 | 98 | Training: build the model and study the window |
| 2024 | 165 | 19 | Choosing the final model |
| 2025 | 130 | 20 | Final test, run only once |
| 2026 | 63 | 14 | Description only (new car rules) |

Table: Table 3. The pairs and how each season is used.

## Measuring success

Being ahead just after both stops is not enough, because a car on cold tyres can be
passed straight back. A pair counts as a **success** only if the chaser is ahead at
the end of every lap from the first lap after both stops through three more laps,
judged from when each car crossed the line. Figure 1 shows one real example and how
it is scored.

![Figure 1. One training example, the 2021 United States Grand Prix. Verstappen (VER) was 0.9 s behind Hamilton (HAM), stopped on lap 10, and Hamilton stopped three laps later. The line shows how far Verstappen was ahead at the end of each lap. It drops by the time his stop cost, recovers on new tyres, and jumps above zero when Hamilton stops. He stayed ahead from lap 14 to lap 17, so the undercut counts as a success.](../R/output/figures/report_replay_cycle.png){width=5.8in}

**Two ways of judging success.** If the rival stops one lap after the chaser, both
stops are done sooner than if it waits three laps. So the two cases would be judged
at different points in the race. To compare them fairly, we also judge every pair
from a **fixed lap**: four laps after the chaser's stop, whenever the rival stopped.
The window curves use this fixed-lap version. The overall success rates and the 2025
test use the first version, judged from both stops. In training, 473 pairs have a
complete result for the first version and 449 for the fixed-lap version, so we never
mix the two.

## Unknown results

If something interrupts the three laps after the stops (another stop, a yellow flag,
a safety car, rain, a car retiring or a missing lap time), we cannot tell whether the
undercut held. We set the pair aside instead of counting it as a failure. On the first
version, 152 of the 922 pairs have no result: 91 in training, 26 in 2024, 16 in 2025
and 19 in 2026. Deleted lap times (56) and yellow flags or safety cars (72) cause most
of them.

This choice matters. In training, 108 of the 473 pairs with a result kept the place
(22.8%). But 73 of the 91 pairs without a result were already behind at the first
check, so they could not have succeeded. Counting them as failures gives 19.8%; a
two-step estimate gives 21.9%. Whatever happened to the other 18, the true training
rate lies between 19.1% and 22.3%. So setting these pairs aside makes undercuts look
up to about 3 points more successful than they were.

## When the rival does not respond

Often the car ahead does not stop within three laps. We looked at 1,761 clean
training stops in 111 races that had a rival from another team up to 6 s ahead, due
to stop around the same time. The rival stopped on the same lap in 9% of cases, one
lap later in 18%, two or three laps later in 17%, and not within three laps in 56%.
The window only describes the 35% of cases where the rival stopped one to three laps
later.
