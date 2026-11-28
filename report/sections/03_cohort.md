# Study population and outcomes

*Section owner: Sumit.*

**Pairs.** A pair is two drivers in the same race whose stops are at most three laps
apart, with no other stop by either in between. The *reference lap* is the lap
before the first stop; all decision-time features are measured at its end. The car
behind at that point is the chaser and the car ahead the leader. The *delay* is the
leader's stop lap minus the chaser's: 1 to 3 is an undercut and the rival's delay
(definitions: `contracts/README.md`, `contracts/schema.csv`). The pipeline finds
7,933 pairs (`data/derived/pairs.csv`).

**Core cohort.** Clean window (green and dry on every lap, complete timing, dry
compounds, no extra stop), different teams, delay 1 to 3, and a starting gap above
0 and up to 6.0 s: **922 pairs in 151 races**, of which 564 pairs in 98 races are in
the training seasons, 165 / 19 in 2024, 130 / 20 in 2025 and 63 / 14 in 2026
(`analysis/coverage/output/core_scope_races_by_split.csv`). Delays 2 and 3 are
pooled (`d23`) because 2025 has only 13 delay-3 pairs. Pooling hides a gradient: in
training, rivals who waited three laps conceded the common lap more often than those
who waited two (39% against 25%, section 6). Teammate pairs (393 of 3,157 clean pairs)
are excluded and used as a sensitivity check.

"Green" means track status 1 on every lap of both cars, so a local yellow flag
anywhere in the window excludes a pair, not only a safety car. Of the 1,558 pairs that
meet the other core conditions, 192 are excluded for local yellows alone, 217 for a
safety car, virtual safety car or red flag, 114 for a lap whose time was deleted for
track limits, 55 for rain, 47 for a non-dry compound and 11 for incomplete laps
(`analysis/sensitivity/output/exclusion_reasons_by_split.csv`, counts by split).

**Outcomes.** The primary outcome, *sustained success* (`success_h3`), is the
chaser ahead at every lap boundary from the later out-lap through three more laps.
When delays are compared, every pair is judged from the same *common lap*
(chaser stop lap + 4) instead (`success_common_h3`). A follow-up interrupted by a
stop, neutralisation, rain, retirement or missing timing is missing, never a
failure. In the training core, 473 of 564 pairs have a complete sustained outcome
(91 missing) and 108 of them succeed (22.8%); 449 have a complete common-lap outcome
(`evaluation/TRAINING_INTEGRATION.json`, `models/output/fit_summary.csv`).

**No response.** A chaser stop with a rival up to 10 s ahead who made no stop
within three laps either side is not a pair; it is its own outcome category
(`data/derived/no_response.csv`, 6,798 records). Rivals on the same stop cycle did
not respond within three laps in most training cases: of 1,761 clean chaser stops
with a different-team rival up to 6 s ahead and the same number of earlier stops
(111 races), the rival stopped on the same lap in 9%, one lap later in 18%, two or
three laps later in 17%, and not within three laps in 56% (62% if same-lap stops are left out, and 53% when
only the nearest car ahead is counted). For
rivals already on a later stop cycle the share is 93%, which is why those are kept
out of the rate (D-016, `analysis/sensitivity/output/no_response_rate.csv`, training
seasons only).

**What the window estimates.** The window is a conditional probability: the chance
that the chaser keeps the place, given the gap and the decision-time features, *if*
the rival stops one lap later (or two to three laps later), the cycle stays green and
dry through the follow-up, and neither car stops again before the comparison lap.
None of these is known when the chaser pits. The rival's delay is part of the
scenario, not a feature (its role in `contracts/schema.csv` is `cycle`), and a
one-lap delay means a green window of four laps while a three-lap delay needs six.
The chance a pit wall faces at the moment of the call would weight the one-lap and
two-to-three-lap curves, and the no-response case, by how often each happens, which
the figures above give for training races.
