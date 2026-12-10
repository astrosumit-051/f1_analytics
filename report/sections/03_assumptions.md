# Assumptions and decisions

We cannot see what teams planned, only what they did. Every result therefore rests on
decisions about how to turn lap records into undercut attempts, and on assumptions
about how those attempts behave. This section lists them in one place, with the reason
for each and what would go wrong if it failed.

## Decisions about the data

1. **One observation per pair.** Any two drivers from different teams who stopped
   within three laps of each other form a pair, so one stop can appear in several
   pairs. *Why:* an undercut is always against a specific rival. *Risk:* pairs that
   share a stop are related; the race baseline in the model and the race-level
   resampling (Section 4.6) allow for this.
2. **Roles are fixed before the stop.** The car behind at the end of the reference
   lap is the chaser. *Why:* this is what a strategist sees when deciding.
3. **The gap is a time, not a distance.** It is the difference in line-crossing times
   at the end of the reference lap, as on the timing screen. *Risk:* one second can
   mean more at some circuits than others; the circuit inputs and each race's own
   baseline absorb part of this.
4. **Success means staying ahead for three laps.** *Why:* it removes passes that are
   undone straight away, while the chaser's tyres are still cold. Section 6.2 shows
   that three laps captures most of these reversals and that five laps changes little.
5. **Gaps up to 6 s.** Beyond 6 s an undercut almost never works, and gaps between
   3.5 and 6 s are needed to see where the window closes.
6. **Only green, dry, fully timed cycles.** *Why:* under a safety car almost everyone
   stops together, and in rain the tyre choice is a different decision, so the gap no
   longer means the same thing. *Risk:* the results say nothing about those races.
7. **Missing outcomes are set aside.** *Why:* an interrupted follow-up does not tell
   us whether the undercut would have held. *Risk:* undercuts look up to about 3 points
   more successful (Section 2.5).
8. **The rival's delay is a scenario, not an input.** Nobody knows when the rival
   will answer, so the model draws one curve for a one-lap answer and one for a
   two-to-three-lap answer, and the user picks. A rival that does not answer at all is
   outside the window (Section 2.6).

## Two measures that need care

**Cars between the two drivers** is the number of cars running between the chaser
and the leader in race order at the end of the reference lap. The count is correct:
an independent recount from the raw laps matched it for all 564 training pairs. Our
expectation, however, did not hold. We expected cars in between to lower the chance,
because a chaser stuck behind other cars loses time. In training, one car between
made no clear difference, and two or more went with *more* success, mostly from 4 to
6 s behind. One possible reason is that the leader was also held up while the chaser
rejoined in clear air, but the data cannot show this. We report it as a side finding
(Section 6.3).

**Traffic at the rejoin** estimates how many cars (the rival excluded) the chaser will
rejoin just behind. Each car's next line crossing is projected from its last crossing
plus its last lap time; if it falls within the 2 s before the chaser would rejoin
after a typical stop at that circuit, the car counts. This projection is crude: its
correlation with the traffic actually met was only 0.06, and assuming a stop 2 to 10 s
shorter never raised it above 0.18. A weak result for this input does not mean that
real traffic does not matter.

## Modelling assumptions

1. The rival responds within one to three laps, and the cycle stays green and dry.
2. Positions are judged at lap ends, so a pass and re-pass within one lap is not seen.
3. Each race has its own baseline chance, and these baselines follow a normal
   distribution. Pairs in different races are independent.
4. The gap acts through a smooth curve, the delay changes the curve's level and slope,
   and every other input shifts the log-odds by a fixed amount at every gap. This does
   not hold for cars between (Section 6.3).
5. Missing outcomes are not very different from complete ones, apart from the known
   failures in Section 2.5.
6. The results are associations, not causes. Teams chose when to undercut, and rivals
   chose their delay, for reasons we cannot see.
7. Racing in 2018 to 2024 resembles the season the model is applied to. Undercuts
   worked less often in 2022 and 2023 than before (Section 6.3), so this is doubtful.
