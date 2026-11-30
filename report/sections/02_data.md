# Data and what counts as an undercut

::: {custom-style="Takeaway"}
**In plain terms.** We use every race from 2018 to the 2026 Brazilian Grand Prix. We keep only clean comparisons: two cars from different teams that pitted within three laps of each other in green, dry running. The undercut counts as a success if the car that stopped first is still ahead three laps after both stops.
:::

**The races.** The source is the F1 Pit Wall snapshot of November 12, 2026: 213,132
driver laps from 193 Grands Prix (2018 to the 2026 race in Brazil) and 6,767 matched
pit stops. Each lap has its time, position, track status, compound, tyre age and
weather. Seasons before 2018 were left out because the public historical source has
lap times and stops but no compounds, tyre age, track status or rain, so clean
windows cannot be built. The raw files are not in the repository, but the whole
analysis is rebuilt from them by a fixed pipeline, and a rebuild on November 28
reproduced the derived tables byte for byte (Appendix B).

**Which stops count.** A *pair* is two drivers from different teams whose stops are at
most three laps apart. The car behind at the end of the lap before the first stop is
the *chaser*; the car ahead is the *leader*. When the chaser stops first, the leader's
*delay* is how many laps later it answered. We keep pairs where:

- every lap of the cycle is green and dry for both cars, with complete timing, dry
  tyres and no extra stop;
- the leader answered one to three laps later;
- the chaser started more than 0 s and at most 6.0 s behind.

Teammates are left out, because a team plans both cars' stops together. That leaves
**922 pairs in 151 races**.^[`analysis/coverage/output/core_scope_races_by_split.csv`.
Appendix A.1 counts every exclusion.]

| Seasons | Pairs | Races | How the seasons are used |
| -------------- | -------- | -------- | ------------------------------------------------ |
| 2018 to 2023 | 564 | 98 | Training: fit and study the window |
| 2024 | 165 | 19 | Model selection, like a practice exam |
| 2025 | 130 | 20 | Locked test, used once, like the final exam |
| 2026 | 63 | 14 | Description under the new regulations |

Table: The core pairs and how each season is used. The split was fixed before any model was fitted.

**What counts as success.** Being ahead at the moment both cars have stopped is not
enough, because a car on colder tyres can be re-passed a lap later. The chaser must be
ahead at the end of every lap from the later of the two out-laps through three more
laps. When the two delay groups are compared, every pair is judged from the same
point instead, the *common lap* (the chaser's stop lap plus four). If the follow-up is
interrupted by another stop, a yellow flag, rain, a retirement or missing timing, the
outcome is recorded as missing and set aside, never counted as a failure. In the
training seasons 108 of the 473 pairs with a complete outcome kept the place (22.8%).

![One real training pit cycle, from the recorded lap times: the 2021 United States Grand Prix. Verstappen was 0.9 s behind Hamilton, stopped on lap 10, and Hamilton stopped three laps later. The line is Verstappen's lead at the end of each lap: it drops by the cost of his stop, closes over the next two laps and jumps when Hamilton stops. Verstappen was ahead at every lap end from the common lap (14) to lap 17, so the undercut held; the simulator's model gave it 55% before the stop. One cycle shows how the outcome is judged, not how often the window is right.](../models/output/simulation/report_replay_cycle.png)

**When the rival does not answer.** Often the rival does not stop within three laps at
all. Then there is no pair, and the window does not apply. Among training chaser
stops with a rival from another team up to 6 s ahead on the same stop cycle, the
rival stopped on the same lap in 9%, one lap later in 18%, two or three laps later in
17%, and not within three laps in 56%. The window describes the 35% or so of cases in
between, where the rival answered one to three laps later.^[Decision D-016.
`analysis/sensitivity/output/no_response_rate.csv`, training seasons only. Details in
Appendix A.1.]
