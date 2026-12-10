# Assumptions and decisions

We cannot see what teams planned, only what they did. So every result depends on
choices about how to turn lap records into undercut attempts, and on assumptions
about how those attempts behave. This section lists them in one place, with the
reason for each and what would go wrong if it were false.

## Choices about the data

1. **One case per pair of cars.** Any two drivers from different teams who stopped
   within three laps of each other form a pair, so one stop can appear in several
   pairs. *Why:* an undercut is always against a specific rival. *Risk:* pairs that
   share a stop are linked. The model allows for this by giving each race its own
   starting level, and our uncertainty ranges re-run the analysis on random sets of
   whole races (Section 4.6).
2. **Roles are set before the stop.** The car behind at the end of the decision lap
   is the chaser. *Why:* this is what a strategist sees when deciding.
3. **The gap is a time, not a distance.** It is the difference in when the two cars
   crossed the line at the end of the decision lap, as on the timing screen. *Risk:*
   one second can mean more at some tracks than others. The track factors in the
   model and each race's own starting level absorb part of this.
4. **Success means staying ahead for three laps.** *Why:* it ignores passes that are
   undone straight away while the chaser's tyres are still cold. Section 6.2 shows
   that three laps catches most of these and that five laps changes little.
5. **Gaps up to 6 s.** Beyond 6 s an undercut almost never works, and gaps between
   3.5 and 6 s are needed to see where the chance runs out.
6. **Only dry, fully timed stops with no safety car or flags.** *Why:* under a safety
   car almost everyone stops at once, and in rain the tyre choice is a different
   decision, so the gap no longer means the same thing. *Risk:* the results say
   nothing about those races.
7. **Unknown results are set aside.** *Why:* if the laps after the stop were
   interrupted, we cannot tell whether the undercut would have held. *Risk:*
   undercuts look up to about 3 points more successful (Section 2.5).
8. **How long the rival waits is a scenario the user picks.** Nobody knows in advance
   when the rival will stop, so the model gives one curve for a rival that stops the
   next lap and one for a rival that waits two or three laps. A rival that does not
   stop at all is outside the window (Section 2.6).

## Two measures that need care

**Cars between** is the number of cars running between the chaser and the rival in
race order at the end of the decision lap. The count itself is correct: a separate
recount from the raw laps matched it for all 564 training pairs. But our expectation
about it was wrong. We expected cars in between to lower the chance, because a chaser
stuck behind other cars loses time. In training, one car between made no clear
difference, and two or more went with *more* success, mostly from 4 to 6 s behind.
One possible reason is that the rival was also held up while the chaser came out of
the pits into clear track, but the data cannot show this. We report it as a side
finding (Section 6.3).

**Cars at the pit exit** estimates how many cars (not counting the rival) the chaser
will come out just behind after its stop. We guess where each car will be on its next
lap by adding its last lap time to its last line crossing. If that lands within the
2 s before the chaser would rejoin after a typical stop at that track, the car counts.
This guess is rough: it agreed only weakly with the traffic the chaser actually met
(correlation 0.06, where 1 would be perfect agreement and 0 none), and assuming a
stop 2 to 10 s shorter never raised it above 0.18. So a weak result for this factor
does not mean real traffic does not matter.

## Assumptions behind the model

1. The rival responds within one to three laps, and conditions stay dry with no
   safety car.
2. Positions are checked at the end of each lap, so a pass and re-pass within one lap
   is not seen.
3. Each race has its own starting level of success (some races are easier to undercut
   in than others), and these levels vary around an average in a bell-shaped way.
   Pairs in different races are unrelated.
4. The chance falls with the gap along a smooth curve. How long the rival waits moves
   the curve up and changes how steeply it falls. Every other factor moves the chance
   up or down by the same amount (on the model's internal scale) at every gap. This
   is not true for cars between (Section 6.3).
5. Pairs with unknown results are not very different from those with results, apart
   from the known failures in Section 2.5.
6. The results show what tends to go together, not what causes what. Teams chose when
   to undercut, and rivals chose when to respond, for reasons we cannot see.
7. Racing in 2018 to 2024 is like the season the model is used on. Undercuts worked
   less often in 2022 and 2023 than before (Section 6.3), so this is doubtful.
