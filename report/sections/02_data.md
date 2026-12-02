# Data and what counts as an undercut

::: {custom-style="Takeaway"}
**In brief.** We use every race from 2018 to the 2026 Brazilian Grand Prix. We keep only clean comparisons: two cars from different teams that stopped within three laps of each other in green, dry running. The undercut counts as a success if the car that stopped first is still ahead three laps after both stops.
:::

**The races.** The data come from the F1 Pit Wall snapshot of November 12, 2026. It
contains 213,132 driver laps from 193 Grands Prix (2018 to the 2026 race in Brazil)
and 6,767 matched pit stops. For each lap it records the lap time, position, track
status, tyre compound, tyre age and weather. We did not use seasons before 2018,
because the public historical data have lap times and stops but no tyre compounds,
tyre age, track status or rain, and without them we cannot find clean pit cycles. The
raw files are not in the repository, but a fixed pipeline rebuilds the whole analysis
from them, and a rebuild on November 28 reproduced the derived tables exactly
(Appendix B).

**Which pit stops count.** A *pair* is two drivers from different teams whose stops
are no more than three laps apart. The car behind at the end of the lap before the
first stop is the *chaser*, and the car ahead is the *leader*. When the chaser stops
first, the leader's *delay* is how many laps later it answered. We keep a pair only
if:

- every lap of the cycle is green and dry for both cars, with complete timing, dry
  tyres and no extra stop;
- the leader stopped one to three laps after the chaser; and
- the chaser started more than 0 s and no more than 6.0 s behind.

We leave out teammates, because a team plans both cars' stops together. That leaves
**922 pairs in 151 races**. Appendix A.1 counts every case that was left out and why.

| Seasons | Pairs | Races | How the seasons are used |
| -------------- | -------- | -------- | ------------------------------------------------ |
| 2018 to 2023 | 564 | 98 | Training: fit and study the window |
| 2024 | 165 | 19 | Model selection, like a practice exam |
| 2025 | 130 | 20 | Locked test, used once, like the final exam |
| 2026 | 63 | 14 | Description under the new regulations |

Table: The core pairs and how each season is used. The split was fixed before any model was fitted.

**What counts as success.** Being ahead just after both cars have stopped is not
enough, because a car on cold tyres can be passed again a lap later. So the chaser
must be ahead at the end of every lap from the later of the two out-laps through three
more laps. When we compare the two delay groups, we judge every pair from the same
point instead, the *common lap* (the chaser's stop lap plus four). If the follow-up is
interrupted by another stop, a yellow flag, rain, a retirement or missing timing, the
outcome is recorded as missing and set aside. It is never counted as a failure. In the
training seasons, 108 of the 473 pairs with a complete outcome kept the place (22.8%).

![One real pit cycle from the training races: the 2021 United States Grand Prix, drawn from the recorded lap times. Verstappen was 0.9 s behind Hamilton, stopped on lap 10, and Hamilton stopped three laps later. The line shows Verstappen's lead at the end of each lap. It drops by the cost of his stop, recovers over the next two laps and jumps when Hamilton stops. Verstappen was ahead at every lap end from the common lap (lap 14) to lap 17, so the undercut counts as a success. The simulator's model gave it a 55% chance before the stop. One cycle shows how an outcome is judged, not how often the window is right.](../R/output/figures/report_replay_cycle.png)

**When the rival does not answer.** Often the rival does not stop within three laps at
all. Then there is no pair, and the window does not apply. We looked at training stops
by a chaser with a rival from another team up to 6 s ahead on the same stop cycle. The
rival stopped on the same lap in 9% of these cases, one lap later in 18%, two or three
laps later in 17%, and not within three laps in 56%. The window describes the 35% or
so of cases in between, where the rival answered one to three laps later.
