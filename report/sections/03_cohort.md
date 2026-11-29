# Study population and outcomes

::: {custom-style="Takeaway"}
**In plain terms.** We study pairs of cars from different teams that pitted within three laps of each other in clean, dry, green-flag running, and ask whether the car that stopped first was still ahead three laps after both stops. Cycles where the rival did not respond, or where a yellow flag, safety car or rain interrupted the cycle, are set aside and counted separately.
:::

**Pairs.** A pair is two drivers in the same race whose stops are at most three laps
apart, with no other stop by either driver in between. The *reference lap* is the lap
before the first stop, and every decision-time feature is measured at its end. The
car behind at that point is the *chaser* and the car ahead is the *leader*. The
*delay* is the leader's stop lap minus the chaser's. A delay of one to three laps is an
undercut, and the delay is how long the rival waited to respond. The pipeline finds
7,933 pairs.^[Definitions: `contracts/README.md` and `contracts/schema.csv`. Pairs:
`data/derived/pairs.csv`.]

**Core cohort.** The analysis uses pairs with a clean window (green and dry on every
lap, complete timing, dry compounds, no extra stop), drivers from different teams, a
delay of one to three laps, and a starting gap above 0 and up to 6.0 s. That leaves
**922 pairs in 151 races**:^[`analysis/coverage/output/core_scope_races_by_split.csv`.]

| Seasons | Pairs | Races |
| --- | --- | --- |
| 2018 to 2023 (training) | 564 | 98 |
| 2024 | 165 | 19 |
| 2025 | 130 | 20 |
| 2026 | 63 | 14 |

Table: Core cohort by season.

Delays of two and three laps are pooled into one group, because 2025 has only 13
three-lap pairs. Pooling hides a gradient: in training, rivals who waited three laps
conceded the common lap more often than those who waited two (39% against 25%,
section 6). Teammate pairs (393 of 3,157 clean pairs) are excluded and used only as a
sensitivity check.

"Green" means track status 1 on every lap for both cars, so a local yellow flag
anywhere in the window excludes a pair, not only a safety car. Of the 1,558 pairs that
meet the other core conditions, 192 are excluded for local yellows alone, 217 for a
safety car, virtual safety car or red flag, 114 for a lap whose time was deleted for
track limits, 55 for rain, 47 for a non-dry compound and 11 for incomplete
laps.^[`analysis/sensitivity/output/exclusion_reasons_by_split.csv`, counts by split.]

**Outcomes.** The primary outcome, *sustained success*, means the chaser is ahead at
every lap boundary from the later of the two out-laps through three more laps. When
delays are compared, every pair is instead judged from the same *common lap*, the
chaser's stop lap plus four. A follow-up interrupted by a stop, a neutralisation,
rain, a retirement or missing timing counts as missing, never as a failure. In the
training core, 473 of the 564 pairs have a complete sustained outcome (91 missing),
and 108 of them succeed (22.8%); 449 have a complete common-lap outcome.^[Code names:
`success_h3` (sustained) and `success_common_h3` (common lap). Sources:
`evaluation/TRAINING_INTEGRATION.json` and `models/output/fit_summary.csv`.]

**No response.** When a chaser stops with a rival up to 10 s ahead who makes no stop
within three laps either side, the two are not a pair. This is a separate outcome,
with 6,798 records.^[`data/derived/no_response.csv`.] It is common. In 1,761 clean
training chaser stops (111 races) with a rival from another team up to 6 s ahead and
on the same stop cycle (the same number of earlier stops), the rival stopped on the
same lap in 9%, one lap later in 18%, two or three laps later in 17%, and not within
three laps in 56%. The no-response share is 62% if same-lap stops are left out, and
53% when only the nearest car ahead is counted. For rivals already on a later stop
cycle it is 93%, which is why those are kept out of the rate.^[Decision D-016.
`analysis/sensitivity/output/no_response_rate.csv`, training seasons only.]

**What the window estimates.** The window is a conditional probability. It is the
chance that the chaser keeps the place, given the gap and the decision-time features,
*if* the rival stops one lap later (or two to three laps later), the cycle stays green
and dry through the follow-up, and neither car stops again before the comparison lap.
None of these is known when the chaser pits. The rival's delay is part of the
scenario, not a feature,^[Its role in `contracts/schema.csv` is `cycle`.] and a longer
delay needs a longer clean stretch: four green laps for a one-lap delay, six for a
three-lap delay. The chance a pit wall actually faces at the moment of the call would
weight the one-lap curve, the two-to-three-lap curve and the no-response case by how
often each happens, and the shares above give those weights for the training races.
