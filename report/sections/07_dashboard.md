# Using the results: the undercut dashboard

## What the dashboard is

Our main deliverable is an R Shiny dashboard that puts the window in front of the
people who would use it. It has three tabs, each answering one question (Table 12).

| Tab | Question it answers | What it shows |
| ------------- | ------------------------------- | ------------------------------------------------------------ |
| Pit Wall | Box now or stay out? | Real 2025 battles replayed lap by lap, with the chance and the call: *box now* at 50% or more, *marginal* at 25% to 50%, *stay out* below 25%. "Reveal what happened" shows the result of that battle only. |
| What-if | How do the gap and the rival's answer change the odds? | Set the gap, the rival's response and recent pace; see the chance, its likely range, how many past cases near that gap held, and the curve. Unconfirmed inputs are folded away and marked as weak. |
| Accuracy | Did the model hold up on races it never saw? | The saved 2025 and 2026 results against the gap-only curve, with a calibration chart. It scores nothing new. |

Table: Table 12. The three tabs of the dashboard.

Every tab uses the final model. The What-if tab refits it on 2018 to 2023, as the
report's window does, so its numbers match Section 5. The Pit Wall and Accuracy tabs
use the version frozen on 2018 to 2024, so the two can differ by a point or two. There
is no cars-between control (Section 6.3).

![Figure 5. The What-if tab. A chaser 1 s behind a rival that pits the next lap has a 46% chance, as in Table 7. Below the number are its likely range, how often similar past cases held, and where the chance falls below 50% and 25%. The chart shows the chance at every gap for both rival responses, with a switch under it for the rival's response; the gap and pace controls sit in the panel on the right.](figures/dashboard_whatif.png){width=5in}

![Figure 6. The Pit Wall tab on a 2025 battle (Las Vegas, lap 28, Hamilton 0.8 s behind Hülkenberg). The model gives 82%, a "box now" call, and the chart shows how the chance rose over the previous laps. The result stays hidden until "Reveal what happened" is pressed.](figures/dashboard_pitwall.png){width=5in}

[Check: the dashboard is in pull request #80 and is not merged yet. Update these two
screenshots and this section if the tabs change before submission.]{.mark}

## A guide for the pit wall

The frozen window can be read as three zones (Figure 7). For a plain pair:

- *Better than even:* less than 1.05 s behind if the rival is expected to answer the
  next lap, and less than 1.24 s if it is expected to wait two or three laps.
- *One in four to even:* 1.05 to 2.01 s for a next-lap answer, and 1.24 to 2.75 s for
  a slower one.
- *Less than one in four:* beyond 2.01 s for a next-lap answer, and beyond 2.75 s for
  a slower one.

![Figure 7. The frozen window (final model fitted on 2018 to 2024, common lap, plain pair) as three zones. Black bars show the 95% range of each boundary from 1,000 refits on resampled races. Triangles and diamonds mark the same boundaries in the 2018 to 2023 fit, for the plain pair and averaged over real pairs.](../R/output/figures/window_zones.png){width=5.6in}

## How to use it

**For the strategist of the car behind:**

1. Read the gap to the car ahead and decide how the rival is likely to answer. If it
   usually covers at once, use the next-lap curve.
2. Adjust for pace. A car that has been clearly quicker over the last three laps can
   try from further back; a slower one needs to be closer (Table 8).
3. Check how many past cases near that gap held. A chance for a situation unlike any
   past race should not be trusted.
4. Lean towards the shorter boundaries. The model was optimistic in 2025, the rival
   may not answer at all, and a slow stop moves every boundary in.

**For the strategist of the car ahead:** the same curve shows how exposed the car is.
Answering the next lap keeps the chaser's chance lowest.

**For the analyst after the race:** judge the call by its chance at the moment of the
decision, not by the result. A 25% undercut should fail three times in four. In a
simulation that plays out the fitted model, 262 of 500 undercuts from 1 s held and
99 of 500 from 3 s; even a coin-flip call fails half the time.

## What it cannot tell you

The dashboard gives the chance of one undercut against one rival, in a green, dry
cycle, if that rival answers within three laps. It is a tool for learning from past
races and discussing a decision, not a live strategy system shown to win races.
