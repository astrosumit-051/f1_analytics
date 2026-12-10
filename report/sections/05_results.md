# Results

## The undercut window

![Figure 2. The undercut window in the 2018 to 2023 training races, for a typical pair, judged at the fixed lap. Blue: the rival stops the next lap. Red: it waits two or three laps. The shaded bands are 95% ranges from 1,000 re-runs on random sets of races. The dots and squares are the actual share of pairs that held in each one-second gap band. The dotted lines mark 50% and 25%.](figures/undercut_window_main_panel.png){width=3.6in}

Figure 2 is the main result. The chance of success falls quickly over the first two
seconds of gap and levels off after three. A rival that waits longer lifts the whole
curve, because the chaser's new tyres have more laps to gain time. The actual rates
follow the curves, although each one rests on only 9 to 65 pairs.

| Gap | Rival stops the next lap | Rival waits 2 or 3 laps |
| --- | --- | --- |
| 0.5 s | 60% (37 to 86%) | 70% (48 to 90%) |
| 1.0 s | 46% (29 to 70%) | 57% (39 to 79%) |
| 2.0 s | 23% (13 to 37%) | 34% (19 to 54%) |
| 3.0 s | 13% (6 to 21%) | 22% (12 to 37%) |
| 5.0 s | 5% (2 to 12%) | 12% (5 to 23%) |

Table: Table 7. Chance of keeping the place for a typical pair, with 95% ranges.

When the rival stops the next lap, the chance drops below 50% at a gap of 0.85 s and
below 25% at 1.87 s. When it waits two or three laps, these points move out to 1.28 s
and 2.63 s. The uncertainty is large: the next-lap 25% point could be anywhere from
1.21 to 2.64 s. Averaged over the real training pairs instead of the typical pair,
the window is wider still: the 25% point is 2.08 s for a next-lap stop and 3.29 s for
a two-to-three-lap wait, partly because many real pairs have cars between them.

## What moves the window

Table 8 starts from a typical pair with a rival that stops the next lap, changes one
thing at a time, and shows the gap at which the chance drops below 25%.

| Situation | Chance drops below 25% at | Evidence |
| -------------------------------------------------- | ------------------ | -------------- |
| Typical pair (starting point) | 1.87 s | |
| Chaser 0.5 s a lap faster over the last three laps | 2.57 s | clear |
| Chaser 0.5 s a lap slower | 1.31 s | clear |
| Rival waits two or three laps instead | 2.63 s | clear |
| Chaser's tyres 5 laps newer / older | 2.15 s / 1.61 s | not confirmed |
| Track 10 °C cooler / hotter | 2.20 s / 1.57 s | not confirmed |
| One car expected just ahead at the pit exit | 1.55 s | not confirmed |
| Pit lane 3 s slower, or overtaking harder | 1.86 s, 1.84 s | no visible effect |

Table: Table 8. Where the window closes as the situation changes. "Clear" means the weight is more than about twice its uncertainty. Cars between is left out (Section 6.3).

**How to use this.** Two things matter in practice: recent pace and how the rival is
likely to respond. A chaser that has been half a second a lap quicker over the last
three laps keeps a one-in-four chance out to about 2.6 s; the same car half a second
slower needs to be within about 1.3 s. A rival expected to wait two or three laps
moves the one-in-four point from 1.87 s to 2.63 s. The other factors move the window
by a few tenths of a second, but the data cannot confirm those shifts, so a
strategist should not rely on them.

## Extra analyses

The proposal promised several extra analyses. All use only the training seasons, and
all describe what happened rather than prove what would happen.

- **A slow stop.** Each extra second in the pit lane lowers the chance of success. At
  a 1 s gap, with the rival stopping the next lap, the undercut keeps a one-in-four
  chance only if the stop is less than 2.8 s slower than usual; at 1.5 s the margin
  is 1.2 s, and from 2 s there is none. When the rival waited two or three laps, the
  undercut held in 38% of pairs with a normal stop and in 0 of 28 when the stop was
  more than 2 s slow.
- **The car ahead.** At the fixed lap, the car behind was in front in 21% of pairs
  when the rival stopped one lap later, 25% after two laps and 39% after three. This
  compares with 16% when both stopped on the same lap and 13% to 16% when the car
  ahead stopped first. The lesson for the car ahead is to respond quickly. Comparing
  only similar pairs (same season, gap and tyre age) keeps this order, but teams chose
  their timing for reasons the data do not show.
- **Tyre choice.** The type of tyre fitted at the stop made no difference we could
  detect.
- **Car and driver strength.** A published study found that about 88% of the
  differences in finishing order come from the car.^[van Kesteren and Bergkamp (2023),
  *Journal of Quantitative Analysis in Sports* 19(4), 273 to 293.] Cars in undercut
  pairs are already close in speed, but the car still shows: when the chaser's car had
  been more than 0.3% faster over the previous five races, 33% of undercuts held,
  against 21% for evenly matched cars and 16% when it was slower. Adding car pace to
  the model improved predictions only by an amount too small to tell apart from
  chance.
