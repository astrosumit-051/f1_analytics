# Extensions

Each result is labelled *evaluated on held-out seasons*, *descriptive* or
*assumption-based*, as the proposal requires. All use the core definitions, the
common lap and the training seasons unless stated.

**1. Pit-stop time tolerance (assumption-based).** Adding the first stopper's
pit-lane time over the race median to the final model (common-lap outcome) gives
-0.40 log-odds per extra second (`analysis/extensions/execution/output/run.json`).
At a 1 s gap a one-lap undercut stays above 25% only if the stop costs less than
2.8 s more than usual; at 1.5 s the margin is 1.2 s, and from 2 s there is none. A
rival who waits two or three laps leaves more room: 4.9 s at 1 s, 2.0 s at 2 s
(`tolerance.csv`). Observed training rates fall the same way: for d23 pairs, 38%
with a normal stop, 28% at 0 to 1 s slow, 15% at 1 to 2 s and 0 of 28 above 2 s
(`observed_by_excess.csv`, descriptive). The model assumes the same slope at every
gap and delay.

**2. The defender's view and the comparison group (descriptive).** Among clean,
different-team training pairs, the trailing car was ahead at the common lap in 21%
of one-lap undercuts, 25% at two laps and 39% at three, against 16% when both
stopped on the same lap and 13% to 16% when the leader stopped first
(`analysis/extensions/defender/results/train/defender_rates.csv`, outcome
`success_common_h0`, with 95% race-bootstrap intervals). This outcome is a single
moment, ahead at the common lap, not the three-lap sustained outcome of the window.
Seen from the leader, a rival who answers within a lap concedes about half as often
as one who waits three laps.

The proposal also promised a comparison matched on season, one-second gap band and
tyre-age difference. On the sustained common-lap outcome, one-lap undercuts kept the
place in 17% of matched pairs against 30% for two-to-three-lap delays (53 shared
strata, 104 matched pairs per group), 17% against 13% for same-lap stops (43 strata,
74 pairs) and 20% against 10% when the leader stopped first (69 strata, 126 pairs)
(`analysis/extensions/defender/results/train/matched_overlap.csv`). Matching on what
the data can match leaves the ordering unchanged: an undercut beats stopping on the
same lap or second, and a slower response helps it. These are associations, since
stops were chosen, not assigned.

**3. Tyre choice at the stop (model-based, training seasons).** Chasers who fitted
the event's middle compound did slightly better than those on the hardest
(coefficient 0.12 for the standardised middle-compound indicator, standard error
0.18, z = 0.7; 386 pairs in 82 races,
`analysis/extensions/tyre_choice/output/coefficients.csv`). A coefficient this much
smaller than its standard error is not evidence of a difference, so the crossings in
`crossings.csv` are illustrative only, and the compound is the team's choice. Softest-compound stops (47 training pairs) are reported descriptively only.

**4. Safety car and VSC (descriptive).** Neutralised windows are rarely usable:
most pairs with a safety car in the window have an interrupted follow-up, so their
outcomes are missing (`analysis/extensions/neutralisation/`). Dry status is not
verified for these rows. We report counts and timing gains only and draw no window
(`analysis/extensions/neutralisation/results/train/`).

Smaller interruptions matter too. The core cohort excludes any cycle with a local
yellow flag (section 3), and those cycles behave differently: in training, 46% of the
133 yellow-only pairs (30 races) were ahead at the later out-lap against 26% in the
core, and the gap holds in every band (72% against 50% up to 2 s, 39% against 22% at
2 to 4 s, 29% against 14% at 4 to 6 s;
`analysis/sensitivity/output/train_excluded_rates.csv`, descriptive). A local yellow
during the cycle goes with nearly double the immediate success; why is not something
these data can say, and the window does not cover these cycles.

**5. 2026 transfer (descriptive).** We scored the 2026 season once, after the
locked test, with the unchanged 2018 to 2024 models and no refit
(`evaluation/locked_results/transfer/`, receipt `evaluation/locked_receipts/transfer.json`).
Of 63 core pairs in 14 races, 44 pairs in 12 races have a three-lap outcome and 36
in 11 races have a common-lap one; the rest are missing and are dropped, not
counted as failures. On the primary outcome the final model's log loss is 0.382
against 0.401 for the gap-only curve, a difference of -0.019 (95% race-bootstrap
interval -0.148 to +0.224); its Brier score is 0.114 against 0.127. On the common
lap the log losses are 0.389 and 0.394 (difference -0.005, -0.133 to +0.214). The
final model is again slightly ahead and again not clearly better. In 2026, 7 of 44
pairs kept the place (15.9%, 95% Wilson interval 7.9% to 29.4%). The final model's
mean prediction (17.4%) and the gap-only curve's (22.5%) both sit inside that
interval, so these data cannot tell the two models' calibration apart (common lap:
18.4% and 23.2% against 6 of 36, 16.7%). One pair moves the score: the final model
gave it 97.8% and it did not keep the place
(`evaluation/locked_results/transfer/calibration.csv`, bin 5). That pair alone adds
0.087 to the final model's log loss of 0.382, which is why the interval on the
difference is so wide. Its tyre-age difference was -33 laps (11 against 44), outside
the training range of -25 to +24 (`analysis/sensitivity/output/feature_support.csv`,
`extreme_predictions.csv`, features only). Because nothing was refitted, the window
is the frozen one reported above; in 2026 the two- or three-lap pairs all have gaps
of 1.6 s or more, so that group's 50% crossing lies outside the gaps this season
observed. With 11 or 12 races these numbers describe one partial season under new
rules; they are not a second test and cannot show that the model transfers. The 2026
season is shown next to 2024 and 2025 in the held-out comparison, rate and
calibration figures in the results section.

**6. Interactive view (descriptive).** An R Shiny app (`demo/`) shows the window and
the observed tables for a chosen gap, delay and outcome. It reads only the handoff
CSVs (`data/derived/pairs.csv`, `window_grid.csv`, `no_response.csv`), fits nothing
at start-up, interpolates only inside the supported grid and filters to the training
seasons before it converts any outcome. Run it with
`Rscript -e "shiny::runApp('demo', launch.browser=TRUE)"`.

**7. Simulation and one-cycle replay (assumption-based).** `models/simulate.py` turns
the window into a Monte Carlo simulator. It refits the final model on the 2018 to 2023
core pairs at the common lap with one extra term, the first stopper's pit-lane time
over the race median (extension 1). For each of 528 scenarios (gap 0.25 to 6 s, delay
group, a stop 0 to 5 s slower than usual) it plays 4,000 pit cycles, each drawing the
coefficients from their estimated uncertainty, a real training pit cycle for the
other features, a race effect and the outcome (`models/output/simulation/scenario_grid.csv`).
With a normal stop, a 3 s gap gives 17% for a one-lap delay and 31% for two or three
laps, somewhat above the window averaged over real pairs (16% and 27%, section 5),
because the simulation also averages over the uncertainty in the coefficients and
draws the other features from all training pairs rather than from those of the delay
group. Replaying the training seasons through the simulator with their own gaps,
delays and stop times puts the observed rate inside the middle 90% of simulated
seasons in all 12 delay-and-gap bands (`season_check.csv`, an in-sample check, not a
test). The numbers rest on assumptions: the fitted model is the true process, the
stop-time slope is the same at every gap and delay, a slow stop changes nothing else,
and the other features do not depend on the gap. A self-contained page
(`models/output/simulation/undercut_lab.html`) shows the simulated surface, runs the
same simulation in the browser and replays eight real training pit cycles. No 2024
to 2026 outcome is used. The two figures below are print versions of the page's
500-race run and one of its replays (`models/simulation_figures.py`; the replay uses
the recorded lap times, not the page's interpolated laps). Because the simulator is
built from the fitted window, they show what the window means over many races and in
one race; they add no evidence for it.

![Five hundred simulated pit cycles at a 1 s gap (top) and a 3 s gap (bottom), with the rival staying out one lap longer and a normal stop; both rows use the same random draws. Each dot is one cycle: blue if the undercut held from the common lap through three more laps, orange if the rival kept the place. The bars show how the predicted chance spreads across the cycles, from the training race situation drawn, the race effect and the uncertainty in the coefficients. At 1 s the call is close to a coin flip (234 of 500 held; 51% in the 4,000-cycle grid), and the middle 90% of cycles have a predicted chance between 12% and 87%. At 3 s, 87 of 500 held (17%). Illustration of the fitted window (final model plus stop time, 2018 to 2023), not evidence for it.](../models/output/simulation/report_monte_carlo_500.png)

![One real training pit cycle, from the recorded lap times: the 2021 United States Grand Prix. Verstappen was 0.9 s behind Hamilton, stopped on lap 10, and Hamilton stopped three laps later. The line is Verstappen's lead at the end of each lap: it drops by the cost of his stop, closes over the next two laps and jumps when Hamilton stops. Verstappen was ahead at every lap end from the common lap (14) to lap 17, so the undercut held; the simulator's model gave it 55% before the stop. One cycle shows how the outcome is judged, not how often the window is right.](../models/output/simulation/report_replay_cycle.png)
