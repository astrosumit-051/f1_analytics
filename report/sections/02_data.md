# Data

The data come from the F1 Pit Wall snapshot of November 12, 2026: 213,132 driver laps
from 193 Grands Prix (2018 to the 2026 Brazilian Grand Prix) and 6,767 pit stops, with
each lap's time, position, track status, tyre compound, tyre age and weather. Earlier
seasons were left out because the public data for them have no tyre or track status
information.

A *pair* is two drivers from different teams whose stops are no more than three laps
apart. We keep a pair only if every lap of the cycle is green and dry for both cars
with complete timing, the leader stopped one to three laps after the chaser, and the
chaser started more than 0 s and no more than 6 s behind. Teammates are left out,
because a team plans both cars' stops together. That leaves **922 pairs in 151
races**, split by season before any model was fitted.

| Seasons | Pairs | Races | Use |
| -------------- | -------- | -------- | ------------------------------------------------ |
| 2018 to 2023 | 564 | 98 | Training: fit and study the window |
| 2024 | 165 | 19 | Choosing the final model |
| 2025 | 130 | 20 | Locked test, used once |
| 2026 | 63 | 14 | Description only (new regulations) |

Table: The pairs and how each season is used.

Being ahead just after both stops is not enough, because a car on cold tyres can be
passed again, so the chaser must stay ahead for three more laps. If the follow-up is
interrupted by another stop, a yellow flag, rain, a retirement or missing timing, the
outcome is set aside, never counted as a failure. In training, 108 of the 473 pairs
with a complete outcome kept the place (22.8%).

![One real training pit cycle, the 2021 United States Grand Prix. Verstappen was 0.9 s behind Hamilton, stopped on lap 10, and Hamilton stopped three laps later. The line is Verstappen's lead at the end of each lap. It drops by the cost of his stop, recovers, and jumps when Hamilton stops. He stayed ahead from the common lap (lap 14) to lap 17, so the undercut counts as a success.](../R/output/figures/report_replay_cycle.png)

Often the rival does not answer at all. Among training stops with a rival from another
team up to 6 s ahead on the same stop cycle, the rival stopped on the same lap in 9% of
cases, one lap later in 18%, two or three laps later in 17%, and not within three laps
in 56%. The window describes only the cases in which the rival answered one to three
laps later.
