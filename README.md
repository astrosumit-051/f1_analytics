# F1 Undercut Window

DSC 355 project on when pitting before a nearby rival produces a sustained positional advantage, and how that depends on the starting gap and on how long the rival waits to stop.

The December 9 validity audit is recorded in issue #70 and D-019. Independent raw
training calculations passed 6,768 checks. The explorer's outcome clocks, defaults,
missingness and threshold labels are corrected. The report now distinguishes
historical association from operational advice and discloses retrospective circuit
inputs and the 3.1-point missing-outcome sensitivity. Frozen predictions and the
saved 2025/2026 evaluations are unchanged. This is an educational and retrospective
tool; live strategy benefit has not been demonstrated.

## Current plan

Start with [the revised proposal](Proposal/F1_Undercut_Window_Proposal_v2.docx) (revision 3, November 19, 2026). It sets the scope from [the coverage audit](analysis/coverage/README.md), which counts the available data for every planned comparison and extension.

Scope decisions made on November 19, 2026:

- The starting gap range extends to 6 seconds, with rival delays of one to three laps.
- Rivals who do not stop within three laps are reported as their own outcome category.
- Cars running between the two drivers are a model feature, not a filter.
- The full Monte Carlo simulator is replaced by a one-cycle replay stretch goal. Extensions follow in the order listed in the proposal.

The planning documents below were written for the earlier pit wall simulator scope (undercut, cover and overcut in R and Shiny). Where they disagree with the revised proposal, the proposal wins.

## The analysis in R

The course requires R, so the whole analysis is reproduced in [R/](R/README.md): pairs and features from the raw snapshot, the models, the window and its bootstrap ranges, the sensitivity checks, extensions 1 to 4, the 2024 selection, the simulation and every report figure. Start with [R/undercut_window_analysis.Rmd](R/undercut_window_analysis.Rmd), which runs top to bottom in a fresh R session; `Rscript R/run_all.R <raw folder>` rebuilds everything, and `Rscript R/verify.R` checks each R table against the Python one. The Python code in `pipeline/`, `models/`, `evaluation/`, `analysis/` and `figures/` stays as the reference for the frozen model and the locked 2025 and 2026 results (DECISIONS D-017).

## Working on this project

- [CONTRIBUTING.md](CONTRIBUTING.md): who owns what, the week-by-week plan, branch and PR rules, and how we check in.
- [CLAUDE.md](CLAUDE.md): rules for the coding agents both partners use.
- [contracts/](contracts/README.md): the handoff tables, units and definitions, with a fake sample to build against.
- [DECISIONS.md](DECISIONS.md): the log of scope and definition decisions.
- [My open issues](https://github.com/astrosumit-051/f1_analytics/issues?q=is%3Aissue+is%3Aopen+assignee%3A%40me), and the milestones [Week 1](https://github.com/astrosumit-051/f1_analytics/milestone/1), [Week 2](https://github.com/astrosumit-051/f1_analytics/milestone/2) and [Final](https://github.com/astrosumit-051/f1_analytics/milestone/3).

## Earlier planning documents

[Planning/](Planning/README.md) was written for the earlier pit wall simulator scope (R and Shiny). Its data reference, field dictionary and session index are still useful; its work split and issues #1 to #6 are superseded by CONTRIBUTING.md and issues #8 to #24.

Raw race data remains in the shared project data folder and is not included in the repository.
