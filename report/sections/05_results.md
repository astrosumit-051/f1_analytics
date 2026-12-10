# Results

## The undercut window

![Figure 2. The undercut window in the 2018 to 2023 training races, for a plain pair, judged from the common lap. Blue: the rival answers one lap later. Red: it waits two or three laps. The shaded bands are 95% ranges from 1,000 refits on resampled races. The dots and squares are the raw share of pairs that held in each one-second gap band. The dotted lines mark 50% and 25%.](figures/undercut_window_main_panel.png){width=3.6in}

Figure 2 is the main result. The chance of success falls steeply over the first two
seconds of gap and levels off after three. A rival who waits longer lifts the whole
curve, because the chaser's new tyres have more laps to gain time. The raw rates
follow the curves, although each rests on only 9 to 65 pairs.

| Starting gap | Rival waits 1 lap | Rival waits 2 or 3 laps |
| --- | --- | --- |
| 0.5 s | 60% (37 to 86%) | 70% (48 to 90%) |
| 1.0 s | 46% (29 to 70%) | 57% (39 to 79%) |
| 2.0 s | 23% (13 to 37%) | 34% (19 to 54%) |
| 3.0 s | 13% (6 to 21%) | 22% (12 to 37%) |
| 5.0 s | 5% (2 to 12%) | 12% (5 to 23%) |

Table: Table 7. Chance of keeping the place for a plain pair, with 95% intervals.

For a one-lap answer, the chance falls below 50% at a gap of 0.85 s and below 25% at
1.87 s. If the rival waits two or three laps, these points move out to 1.28 s and
2.63 s. The ranges are wide: the one-lap 25% point could sit anywhere from 1.21 to
2.64 s. Averaged over the real training pairs rather than the plain pair, the window
is wider still: the 25% point is 2.08 s for a one-lap answer and 3.29 s for two or
three laps (Appendix A.2), partly because many real pairs have cars between them.

## What moves the window

Starting from the plain pair with a one-lap answer, Table 8 changes one thing at a
time and shows where the chance falls below 25%.

| Situation | Chance falls below 25% at | Evidence |
| -------------------------------------------------- | ------------------ | -------------- |
| Plain pair (reference) | 1.87 s | |
| Chaser 0.5 s a lap faster over the last three laps | 2.57 s | clear |
| Chaser 0.5 s a lap slower | 1.31 s | clear |
| Rival waits two or three laps instead | 2.63 s | clear |
| Chaser's tyres 5 laps younger / older | 2.15 s / 1.61 s | not confirmed |
| Track 10 °C cooler / hotter | 2.20 s / 1.57 s | not confirmed |
| One car projected just ahead at the rejoin | 1.55 s | not confirmed |
| Pit lane 3 s slower, or overtaking harder | 1.86 s, 1.84 s | no visible effect |

Table: Table 8. Where the window closes as the situation changes. "Clear" means the estimate is more than about two standard errors from zero. Cars between is left out (Section 6.3).

**How to use this.** Two inputs matter in practice: recent pace and the rival's likely
answer. A chaser that has been half a second a lap quicker over the last three laps
keeps a one-in-four chance out to about 2.6 s; the same car half a second slower needs
to be within about 1.3 s. A rival expected to wait two or three laps moves the
one-in-four point from 1.87 s to 2.63 s. The other inputs move the window by a few
tenths of a second, but the data cannot confirm those shifts, so a strategist should
not lean on them.

## Extensions

The proposal promised several extensions. All use the training seasons only, and all
describe or model what happened rather than prove what would happen.

- **A slow stop.** Each extra second in the pit lane lowers the log-odds of success
  by 0.40. At a 1 s gap, a one-lap undercut keeps a one-in-four chance only if the
  stop costs less than 2.8 s more than usual; at 1.5 s the margin is 1.2 s, and from
  2 s there is none. When the rival waited two or three laps, the undercut held in 38%
  of pairs with a normal stop and in 0 of 28 when the stop was over 2 s slow.
- **The car ahead.** At the common lap, the car behind was ahead in 21% of pairs when
  the leader answered one lap later, 25% after two laps and 39% after three, against
  16% for same-lap stops and 13% to 16% when the leader stopped first. The lesson for
  the leader is to answer quickly. Matching on season, gap and tyre age keeps this
  ordering, but teams chose their timing for reasons the data do not show.
- **Tyre choice.** The compound fitted at the stop made no difference we could detect.
- **Car and driver strength.** A published study attributed about 88% of the
  variation in finishing order to the car.^[van Kesteren and Bergkamp (2023),
  *Journal of Quantitative Analysis in Sports* 19(4), 273 to 293.] Undercut pairs
  already have similar cars, but the car still shows: when the chaser's car had been
  more than 0.3% faster over the previous five races, 33% of undercuts held, against
  21% for evenly matched cars and 16% when it was slower. Adding car pace to the model
  improves forecasts only within the noise.
