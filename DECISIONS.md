# Decisions

One entry per decision that changes scope, a shared definition, a handoff contract,
the season split, or who owns what. Chat is for talking; this file is the record.

**How to add one.** Copy the template to the bottom, take the next number, and open a
PR. The other partner reviews it like any other PR. Never rewrite an accepted entry:
add a new one that says which entry it supersedes, and change the old one's status to
`superseded by D-0xx`.

```
## D-0xx  Short title
- Date: YYYY-MM-DD
- Status: proposed | accepted | superseded by D-0yy
- Decided by: Sumit, Aiden
- Issue or PR: #nn
- Decision: what we will do, in one or two sentences.
- Why: the reason, with the number or table that backs it.
- Affects: files, columns or issues that must change.
```

---

## D-001  Scope follows proposal revision 3
- Date: 2026-11-19
- Status: accepted
- Decided by: Sumit, Aiden
- Issue or PR: #7
- Decision: The question is the undercut window as a probability curve. Gap range up to
  6 s, rival delays of 1 to 3 laps, rivals who do not stop within 3 laps are their own
  outcome category, cars between the two drivers are a model feature, and the Monte
  Carlo simulator becomes the one-cycle replay stretch goal. Extensions in order:
  execution tolerance, defender's view, tyre choice, safety car (descriptive), 2026
  transfer, replay. Rain is out of scope.
- Why: the coverage audit (`analysis/coverage/README.md`) found 922 core pairs in 151
  races and showed the window's edge lies between 3.5 and 6 s.
- Affects: everything. `Planning/` and the old issues #1 to #6 describe the earlier
  simulator and Shiny scope and are superseded.

## D-002  Division of labour
- Date: 2026-11-19
- Status: accepted
- Decided by: Sumit, Aiden
- Issue or PR: this PR
- Decision: Partner A (Sumit, @astrosumit-051) owns data and models: pairs, features,
  the success model, model selection, and extensions 1 and 3. Partner B (Aiden,
  @aidenh144) owns evaluation and the story: validation, bootstrap, charts, extension
  2, extensions 4 and 5, the demo and the report. The contracts, the model freeze and
  the locked test are shared.
- Why: splitting by pipeline stage means the two of you only meet at the handoff files.
- Affects: `CONTRIBUTING.md`, labels `owner: A` and `owner: B`.

## D-003  Season split and holdout rules
- Date: 2026-11-19
- Status: accepted
- Decided by: Sumit, Aiden
- Issue or PR: this PR
- Decision: Train 2018 to 2023, tune 2024, test 2025 once, 2026 as a descriptive
  transfer check. Resampling is by whole race. 2024 outcomes are read only in issues
  labelled `holdout`; 2025 outcomes only in the locked-test issue after a model-freeze
  entry exists here.
- Why: only 2018 to 2023 outcome rates were inspected during the audit, so 2024 and
  2025 are still unseen.
- Affects: `contracts/README.md`, every evaluation script.

## D-004  Handoff contracts v1
- Date: 2026-11-19
- Status: accepted by D-015 (Sumit; Aiden has not reviewed)
- Decided by: Sumit, Aiden
- Issue or PR: this PR
- Decision: The tables, columns, units and definitions in `contracts/schema.csv` and
  `contracts/README.md`, version 1. B builds against `contracts/fake/` until A's real
  files land.
- Why: fixing names and definitions first lets both partners work in parallel.
- Affects: all handoff files.

## D-005  Where handoff files live
- Date: 2026-11-19
- Status: accepted by D-015 (Sumit; Aiden has not reviewed)
- Decided by: Sumit, Aiden
- Issue or PR: this PR
- Decision: Derived handoff tables are committed under `data/derived/` so both partners
  and their agents get them with `git pull`. Raw race data is never committed; it stays
  in the shared data folder and the pipeline reads it from a path given on the command
  line.
- Why: the derived tables are a few MB at most, and B cannot run A's pipeline without
  the raw snapshot.
- Affects: `data/derived/`, `.gitignore`.

## D-006  How rejoin traffic is measured
- Date: 2026-11-19
- Status: accepted
- Decided by: Sumit, Aiden
- Issue or PR: #8, #10
- Decision: `rejoin_traffic_cars` is projected at decision time: the cars, rival
  excluded, whose next line crossing after the first stopper's crossing at the end of
  `ref_lap` (their last crossing plus their last lap time) falls between P - 2 s and
  P s later, where P is `circuit_pitlane_median_sec`. Those are the cars that would be
  up to 2 s ahead after the stop. The audit's measure (cars within 2 s ahead at the
  end of the out-lap) is observed after the stop and is no longer used as a feature.
- Why: a feature that is only known after the stop can make the window look better
  than a pit wall could use. On the 922 core pairs the two measures agree in 61% of
  rows (correlation 0.15), so the choice matters.
- Affects: `contracts/schema.csv` (`pairs.rejoin_traffic_cars` description),
  `pipeline/features.py`, issue A2 (#10).

## D-007  Language for models and demo (open)
- Date: 2026-11-19
- Status: accepted by D-015 (Sumit; Aiden has not reviewed)
- Decided by: to decide in the contracts issue
- Issue or PR: contracts issue
- Decision: Recommended: Python (pandas, statsmodels or a mixed-model package) for the
  pipeline and models, since the coverage audit is already Python. The demo can be
  Python or R Shiny; it only reads `window_grid` and `pairs`, so it does not have to
  match.
- Why: the handoff contracts are plain CSV plus one command, so either language works,
  but each partner's code should use one.
- Affects: `models/`, `demo/`, `requirements.txt` or `renv.lock`.

## D-008  Aiden implementation review and remaining contract decisions
- Date: 2026-11-19
- Status: superseded by D-015
- Decided by: Aiden implementation review; Sumit's shared approval pending
- Issue or PR: #8
- Decision: Keep v1 unchanged during development. Aiden has verified that the four
  tables support primary evaluation, observed common-lap comparisons and the local
  application. This is conditional engineering signoff, not acceptance by both
  partners of D-004 through D-007. Resolve the items in contracts/AIDEN_REVIEW.md
  before production integration or declaring the contracts frozen.
- Why: Independent implementation found that the public command promises only
  success_h3 while response curves need success_common_h3, no-response rates lack
  an agreed denominator, and observed rejoin traffic cannot be a live feature.
- Affects: #8, #11, #13, #17, #19, #20, #21. Proposed implementation choices are
  Python evaluation/figures with an R Shiny CSV-only app; a model-owned common-lap
  prediction/grid interface; merged model/input hashes and both signoffs before
  one locked evaluation. None is silently marked accepted by this entry.

## D-009  Entry point takes an optional outcome; models use Python
- Date: 2026-11-21
- Status: accepted by D-015 (Sumit; Aiden has not reviewed)
- Decided by: Sumit; Aiden to review
- Issue or PR: #11
- Decision: The fit-and-predict command keeps its four arguments and adds an
  optional `--outcome` (default `success_h3`, also `success_h0`, `success_h5`,
  `success_common_h3`), so the common-lap curves come from a model fitted on the
  common-lap outcome rather than relabelled primary probabilities. The models are
  Python (numpy, pandas, scipy); this settles the models half of D-007. Predictions
  are for a new race: the race random intercept is integrated out, not set to zero.
  The primary model has 11 fixed effects plus the race SD (the proposal's "about 10"):
  the delay interaction is a d23 shift plus a d23 x linear-gap slope, not a full
  spline-by-delay interaction, to stay near that limit.
- Why: Aiden's contract review (PR #34, proposed D-008) found the v1 command could
  only promise `success_h3`, while the window charts compare delays at the common lap.
  108 sustained successes in training support about 10 parameters.
- Affects: `models/fit_predict.py`, `contracts/README.md` (entry point section),
  `evaluation/bootstrap.py` command adapter (Aiden: it can now pass `--outcome`).

## D-010  Final model chosen on 2024; pace and temperature join the pairs contract
- Date: 2026-11-21
- Status: accepted by D-015 (Sumit; Aiden has not reviewed)
- Decided by: Sumit; Aiden to review
- Issue or PR: #14
- Decision: The final model is `final_v1`: `primary_v1` plus recent pace difference
  and track temperature, 13 fixed effects plus the race SD, chosen by the selection
  rule in `models/tune.py`, which was committed before any 2024 outcome was scored.
  Two `pairs` columns are added with role `feature`: `recent_pace_diff_sec` and
  `track_temp_c` (definitions in `contracts/schema.csv`, built by
  `pipeline/candidates.py`). The era term is not used.
- Why: on the 2024 core pairs with a complete 3-lap outcome (139 pairs, 18 races),
  tune log loss was 0.470 for the gap-only baseline, 0.422 for `primary_v1`, 0.415
  with pace, 0.417 with temperature, 0.426 with era, and 0.411 with pace and
  temperature together. Brier fell the same way (0.150, 0.136, 0.129 combined). The
  primary-minus-baseline interval excludes zero; the pace/temperature gains are
  within race-bootstrap noise but met the rule fixed in advance
  (`models/output/tuning/`). Adding teammate pairs to the fit barely changes the
  coefficients or the tune score.
- Affects: `contracts/schema.csv`, `contracts/fake/`, `data/derived/pairs.csv`,
  `models/`, the freeze and locked test (#19). The model exceeds the proposal's
  "about 10 parameters"; that is stated as a limitation.

## D-011  2025 results seen in the companion prototype before the freeze
- Date: 2026-11-21
- Status: accepted by D-015 (Sumit; Aiden has not confirmed the description)
- Decided by: Sumit; Aiden to review
- Issue or PR: #26, #19
- Decision: Record that the companion R prototype in PR #26 (not merged) reports
  2025-26 pace error and a 2025 Brier score in `CALCULATION_NOTES.md`, so some 2025
  outcomes were looked at before the model freeze. That prototype uses a different
  model and none of its numbers enter the report. `final_v1` was chosen on 2024 by
  the rule in `models/tune.py` (D-010) and no Partner A script has read a 2025
  outcome. The locked test goes ahead, and the report states this caveat.
- Why: the holdout rules require any exposure to be written down before #19.
- Affects: #19, `report/sections/07_limitations.md`.

## D-012  Model freeze for the locked 2025 test
- Date: 2026-11-21
- Status: accepted
- Decided by: Sumit, Aiden
- Issue or PR: #19
- model_ids: baseline_gap_v1 final_v1
- Commit hash: 539fdca1ff0c27322b13d77fd597aa7b2e0ea885
- Decision: Freeze `baseline_gap_v1` (comparison) and `final_v1` (D-010) for
  `success_h3` and `success_common_h3`, each refitted once on the 2018-2024 core
  rows (729 pairs, 117 races) by `models/freeze.py`. The frozen inputs are
  `data/derived/frozen/predictions.csv` (fitted_on `train+tune`, all splits) and
  `data/derived/frozen/window_grid.csv`, whose bands come from 1,000 whole-race
  bootstrap refits of 2018-2024 (seed 355); crossings and their ranges are in
  `data/derived/frozen/crossing_intervals.csv`. Hashes are in
  `data/derived/frozen/freeze.json`. Test and transfer rows are read with every
  outcome column dropped. No model, feature, threshold or grid changes after the
  locked test is seen.
- Sign-off: these lines take effect only when the sign-off PR merges, and that PR
  must not merge without Aiden's approving GitHub review; his approval is his
  sign-off. The commit hash is the freeze code of record (outcome-free reads of test
  and transfer lines); the frozen files are byte-identical to the first freeze commit.
- Affects: #19, #20, `evaluation/locked_run.py` inputs.

## D-013  Correction: the freeze and the locked test were signed off by Sumit alone
- Date: 2026-11-27
- Status: accepted
- Decided by: Sumit
- Issue or PR: #49, #19
- Decision: Aiden did not review or approve PR #49 and has not signed off D-012 or
  `evaluation/locked_authorization.json`. Sumit merged #49 and authorized the single
  2025 run on his own, because Aiden was unable to. The names "Sumit, Aiden" in D-012
  and `aidenh144` in the authorization's `signoffs` were left in place only because
  `evaluation/locked_run.py` requires both partners; they do not record an approval
  by Aiden. This entry is committed and pushed before the locked run.
- Why: the record must say who actually signed off.
- Affects: #19, the report (methods and limitations say the freeze had one sign-off).

## D-014  2026 transfer check authorized by Sumit alone
- Date: 2026-11-27
- Status: accepted
- Decided by: Sumit
- Issue or PR: #20
- Decision: Sumit authorized the single descriptive 2026 transfer check of the
  unchanged 2018-2024 models. As with D-013, Aiden has not reviewed it; `aidenh144`
  in `evaluation/transfer_authorization.json` is there only because
  `evaluation/locked_run.py` requires both partners and does not record his approval.
  The authorization pins the committed 2025 receipt by hash. No refit.
- Why: the record must say who actually signed off.
- Affects: #20, the report's transfer paragraph.

## D-015  Close the entries still marked proposed before submission
- Date: 2026-11-28
- Status: accepted
- Decided by: Sumit (Aiden has not reviewed; as in D-013, his name is not an approval)
- Issue or PR: #55
- Decision: The entries that were still `proposed` are settled as built. D-004 and
  D-005 are accepted: the contract is v1 plus D-010's two columns, and the handoff
  tables live in `data/derived/` and pass `contracts/check_contract.py`. D-007 is
  accepted: Python for the pipeline, models, evaluation and figures (top-level
  `requirements.txt`), and R Shiny for the demo in `demo/`, which reads only the
  handoff CSVs. D-008 is superseded: its open items were settled by D-009 (the
  `--outcome` entry point), D-006 (decision-time rejoin traffic), D-012 and D-013 (hashes,
  freeze and sign-off) and D-016 (the no-response denominator). D-009, D-010 and D-011
  are accepted as written. This entry changes no model, feature, outcome, threshold,
  grid or result.
- Why: the project audit of Nov 28 found that the accepted freeze (D-012) rests on
  D-009 and D-010, which were still marked proposed.
- Affects: the status lines of D-004, D-005, D-007, D-008, D-009, D-010 and D-011.

## D-016  Denominator for the descriptive no-response rate
- Date: 2026-11-28
- Status: accepted
- Decided by: Sumit (Aiden has not reviewed)
- Issue or PR: #55
- Decision: The report gives the no-response rate for the 2018-2023 training seasons
  only. A record is a chaser stop and a different-team rival 0 to 6 s ahead at the end
  of the lap before the stop, where neither car was in the pits at that moment, the
  rival had not stopped in the three laps before, the window from that lap to the
  chaser's out-lap is clean in the `no_response` sense, and the rival ran at least
  three more laps. The rival responded if it stopped within three laps (a same-lap
  stop counts as a response and is shown separately). The headline rate uses records
  where both cars had made the same number of earlier stops; rivals already on a
  later or earlier stop cycle are shown separately. The `no_response` handoff table
  and its columns are unchanged. Built by `analysis/sensitivity/raw_checks.py`.
- Why: D-008 left the denominator open, and the audit found that 311 of the 1,349
  clean training no-response records with the rival within 6 s involve a rival that
  had already made more stops than the chaser, so "no response" does not describe an
  undercut chance for them (`analysis/sensitivity/output/no_response_rate.csv`).
- Affects: `analysis/sensitivity/`, report sections 3 and 5. No outcome of the window
  model, no exclusion and no held-out season changes.

## D-017  The analysis is reproduced in R; the frozen results stay as they are
- Date: 2026-11-30
- Status: accepted
- Decided by: Sumit (Aiden has not reviewed)
- Issue or PR: #61
- Decision: The course grades R code, so the analysis is ported to R in a new `R/`
  folder. This supersedes the language part of D-007 and D-009 for the analysis; the
  Python code stays as the reference and as an independent check. The port is a
  translation, not a redesign: the same definitions, cohort, outcomes, features,
  model (`final_v1` and the gap-only baseline, fitted by the same 25-node
  Gauss-Hermite likelihood), selection rule and grids. Its target is to reproduce
  the committed Python numbers. Where R and Python disagree beyond rounding, the cause
  is found and recorded in a later entry; no definition or model choice is changed to
  move a result. Holdout rules for the port: training seasons are used freely; 2024
  outcomes are read only to reproduce the selection scores already in
  `models/output/tuning/` and to refit the frozen model on 2018-2024; the R loader
  drops the 2025 and 2026 outcome columns, so no R code reads them; the locked test
  and the 2026 check are not re-run. R checks instead that its 2025 and 2026
  predictions equal `data/derived/frozen/predictions.csv`, and shows the locked scores
  from `evaluation/locked_results/`.
- Why: the rubric's R code item ("runs top to bottom in a fresh session, commented,
  reproducible"). This entry is written before any R result exists, because 2025 and
  2026 have already been seen and a port that made new choices could no longer be
  tested on them.
- Affects: new `R/`; `README.md`, `report/` (Appendix B) once the port reproduces the
  numbers. No handoff table, frozen model or held-out result changes.

## D-018  The report quotes the R runs for ranges, simulation counts and figures
- Date: 2026-11-30
- Status: accepted
- Decided by: Sumit (Aiden has not reviewed)
- Issue or PR: #61
- Decision: Point estimates are the same in R and Python, but bootstrap ranges and
  Monte Carlo counts depend on random draws, and R draws its own. The report quotes
  R's: the bootstrap ranges (training window, averaged window, horizons, season
  cross-validation, out-of-bag scores, 2024 differences), the simulation counts and
  every figure come from `R/output/`. The locked 2025 and 2026 scores and their
  intervals stay as recorded in `evaluation/locked_results/`, because R does not
  score those seasons (D-017). Footnotes for deterministic numbers may keep naming the
  Python files, which R reproduces cell for cell.
- Why: a reader who runs the R Markdown file should see the numbers in the report.
  The differences are resampling noise (for example the one-lap 25% range moves from
  1.29-2.71 s to 1.21-2.64 s, and the 500-cycle count at 1 s from 234 to 262).
- Affects: `report/` (sections 2, 4, 6, Appendices A and B). No model, definition,
  point estimate or held-out result changes.

## D-019  Extension 8: car and driver strength, training seasons only
- Date: 2026-12-02
- Status: accepted
- Decided by: Sumit, 2026-12-10, by asking to merge PR #67 (Aiden has not reviewed)
- Issue or PR: #66
- Decision: Add an eighth extension that measures car and driver strength from races
  before the one predicted and asks whether it changes the undercut chance. Car
  strength is the team's race pace over its last five races (headline: restarted at
  the 2022 rule change), with grid position and constructor standings as
  alternatives; driver strength is the median gap to the teammate over the last ten
  races. Each enters as chaser minus leader. They are tested by adding each to
  `final_v1` and leaving out one training season at a time; results are model-based
  and from 2018-2023 only. `final_v1`, the frozen predictions, the locked results and
  the pairs contract do not change: the measures live in the extension's own tables,
  not in `contracts/`.
- Why: Sumit asked whether car or driver performance matters (van Kesteren and
  Bergkamp 2023 attribute about 88% of the variance in finishing order to the car).
  A new term cannot get a clean held-out test now: 2025 and 2026 are spent and 2024
  chose `final_v1`, so a second look at 2024 would be inflated by that choice. The
  raw snapshot has no qualifying times, so grid position stands in for qualifying.
  Car race pace improves season cross-validated log loss by 0.005 (3-lap outcome) and
  0.010 (common lap), both within the bootstrap range of zero; driver measures add
  little.
- Affects: new `analysis/extensions/car_driver/`, `R/13_car_driver.R` (step 6b of
  `R/run_all.R`), `R/verify.R`, `R/output/extensions/car_driver/`,
  `R/output/figures/car_driver.png`, `report/` (section 4, Appendix A.5, limitations,
  AI-use table), the R Markdown walkthrough.

## D-020  The Pit Wall Assistant demo shows each 2025 battle's recorded result
- Date: 2026-12-08
- Status: accepted
- Decided by: Sumit, 2026-12-08 (Aiden has not reviewed). This is an exception to the CLAUDE.md
  rule that 2025 outcomes are read only in the locked-test issue. It covers only the
  per-battle reveal described here.
- Issue or PR: #68
- Decision: The class demo in `R/pitwall/` replays the 130 core pit battles of 2025.
  On every lap before the stop it shows the frozen `final_v1` chance (the 2018-2024
  refit of D-012, never refitted) from the features known at the end of that lap.
  After a "reveal" it shows that one battle's recorded `success_h3`, follow-up status
  and comparison-lap gap. The demo computes no rate, score, calibration or summary of
  2025 outcomes, and the only 2025 summary it quotes is the recorded locked result
  (about 23% predicted against 16.7% observed, `evaluation/locked_results/test/`).
  The headline chance blends the one-lap and two-to-three-lap responses with the
  share of one-lap responses among the 2018-2023 core pairs (0.566, a count, not an
  outcome). The decision-lap chance must equal `R/output/frozen/predictions.csv`;
  `R/pitwall/test_pitwall.R` checks it.
- Why: the locked test ran once on 27 November (D-013) and its scores are published,
  so showing a single battle's result changes nothing that could still be tested.
  2025 is the honest season for a demo because the model never saw it. 2026 is left
  out, because its transfer check (D-014) is descriptive only.
- Affects: new `R/pitwall/`, one row in `R/README.md`. No handoff table, model, frozen
  prediction or held-out score changes.

## D-021  Validity audit after the freeze
- Date: 2026-12-09 (audit); 2026-12-10 (this entry)
- Status: proposed by Aiden in #71 as D-019, renumbered because D-019 and D-020 were
  already taken on `main`; Sumit to accept
- Decided by: Aiden (audit, #70 and #71); Sumit to confirm
- Issue or PR: #70, #71
- Decision: Keep the audit's code fixes: the explorer compares rival delays only at
  the common lap, resets each outcome's plain profile, shows missing outcomes and
  races, and labels multiple threshold crossings; `read_pairs()` refuses a year whose
  split label is wrong; `R/verify.R` fails on a missing column or an unexpected
  difference; the desktop bundle copies training rows only. Keep the historical
  feature builder unchanged, with a warning where a circuit absent from 2018-2023
  takes its pit-lane median from its first later race. The short report states this
  (4 core 2026 pairs at Sepang, no 2025 pair), that the season cross-validation
  reused circuit averages built from all training seasons, that the 2025 Wilson
  interval ignores races, and the prototype exposure of D-011 beside the 2025 result.
  No model, feature value, outcome rule, season split, frozen prediction, locked score
  or receipt changes, and no held-out outcome is rescored.
- Why: an independent recalculation from the raw laps agrees with all 6,768 training
  values (`evaluation/audit_2026_12_09.json`), but the audit found interface and
  wording issues. Fixing the circuit fallback after seeing the test results cannot
  create a new untouched test, so it is disclosed rather than refitted.
- Affects: `R/`, `pipeline/features.py` (warning only), `evaluation/`, `demo/`,
  `report/sections/` (a few sentences). `report/build.py`, the committed Word and PDF
  exports and the long-report rewrite in #71 are not taken.

## D-022  Which inputs of the final model the report relies on
- Date: 2026-12-10
- Status: accepted (Sumit chose "option A" in the project thread); Aiden to review
- Decided by: Sumit; Aiden has not reviewed
- Issue or PR: #76
- Decision: Keep `final_v1` as the frozen and tested model, with every coefficient,
  window edge, frozen prediction and locked score unchanged. The report presents the
  gap, the rival's delay and recent pace as the inputs that hold up; cars between as a
  step at two cars that the straight-line term does not capture; and tyre-age
  difference, rejoin traffic, track temperature, pit-lane time and overtaking
  difficulty as not confirmed. The R explorer stops the cars-between slider at 3,
  marks the five weak inputs and warns when a setting has no training pair behind it
  (more cars between than any pair within 0.5 s of the gap, or a combination further
  from every training pair than 99% of pairs are from their nearest). The Pit Wall
  Assistant marks the weak inputs and adds a "read as rough" note per lap. No smaller
  model replaces `final_v1`: one chosen now could not be given an untouched test.
- Why: Sumit and Aiden doubted the model because the sample is small and the explorer
  gave 93% with nine cars between at a 1 s gap. Train-only checks
  (`analysis/sensitivity/model_checks.py`, 2018-2023 outcomes only) found no coding
  error, but: a gap + delay + pace model matches `final_v1` in leave-one-season-out
  log loss (0.464 against 0.463); `final_v1`'s calibration slope there is 0.74; cars
  between shows a step at two cars, mostly at gaps of 4 to 6 s, and no training pair
  under 1 s had more than one car between; success fell from about 26% (2018-2021) to
  18% (2023), and holding 2023 out the model predicted 26%.
- Affects: `analysis/sensitivity/`, `R/explorer/`, `R/pitwall/`, `report/sections/`.
  No contract, shared definition, model, prediction or locked result changes.

## D-023  Cars between is not a control; it is a side finding
- Date: 2026-12-10
- Status: accepted (Sumit chose "Hide them, keep final_v1" in the project thread);
  Aiden to review
- Decided by: Sumit; Aiden has not reviewed
- Issue or PR: #76 (builds on D-022)
- Decision: `final_v1` keeps cars between as one of its inputs, so every coefficient,
  window edge, frozen prediction and locked score stays the same. The R explorer no
  longer offers cars between as a control and holds it at none, the plain pair's
  value, which is how the report draws the window. The report and the slides call cars
  between a side finding (a step at two cars, mostly from far back) and drop the two
  cars-between rows from "what moves the window". The chaser's race position (Aiden's
  PR #74) is not added to the model; the report names it only as future work. The
  Pit Wall Assistant still shows each lap's recorded cars between, because it replays
  the frozen chance from the recorded inputs.
- Why: the straight-line term gave impossible answers at small gaps (93% with nine
  cars at 1 s), the data show only a step at two cars, and a model with the gap, the
  delay and recent pace predicts left-out training seasons as well (D-022). Refitting
  without cars between would leave the reported model without an untouched test.
- Affects: `R/explorer/`, `report/sections/`, the class slides. No contract, model,
  prediction or locked result changes.
