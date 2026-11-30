```{=openxml}
<w:p><w:r><w:br w:type="page"/></w:r></w:p>
```

# Appendix B: Sources and reproducibility {-}

Every number in this report comes from a file committed to the project repository,
and the footnotes name it. This appendix says how those files are made and how to
check them.

**Raw data.** The raw F1 Pit Wall snapshot (November 12, 2026 export) is not in the
repository and must never be committed. Its SHA-256 hashes are, so a local copy can be
checked before anything is rebuilt.^[`data/raw_snapshot.sha256`. Check a local copy
with `grep -v '^#' data/raw_snapshot.sha256 | sha256sum -c` from inside the snapshot
folder.] Every script that needs the raw files takes their path as an argument.

**Rebuilding the analysis.** Run from the repository root, in this order. Each
folder's README gives the options.

1. *Pairs and features:* `python pipeline/build_pairs.py <raw folder>` writes
   `data/derived/pairs.csv` and `no_response.csv`, with the feature columns still
   blank; `python pipeline/features.py <raw folder>` fills the decision-time features;
   `python pipeline/candidates.py <raw folder> --write-pairs` adds the two terms chosen
   on 2024 (recent pace and track temperature); then
   `python contracts/check_contract.py pairs data/derived/pairs.csv` checks the table.
2. *Training fits:* `python models/build_outputs.py` writes `models/output/`,
   `data/derived/predictions.csv` and `window_grid.csv`.
3. *Bootstrap intervals:* `python evaluation/bootstrap.py`, with the options in
   `evaluation/training_runs/README.md`, writes `evaluation/training_runs/`.
4. *Sensitivity checks:* `python analysis/sensitivity/window_checks.py` and
   `python analysis/sensitivity/raw_checks.py <raw folder>` write
   `analysis/sensitivity/output/`.
5. *Figures:* `python figures/plot_windows.py` (options in `figures/README.md`) writes
   `figures/training/`; `python report/figures/make_report_figures.py` writes
   `report/figures/`.
6. *Simulation:* `python models/simulate.py`, then
   `python models/simulation_figures.py <raw folder>`, write
   `models/output/simulation/`.
7. *Report:* `sh report/build.sh` writes `report/build/undercut_window_report.docx`.

The 2024 selection, the 2025 locked test and the 2026 check are deliberately not in
this list. They were each run once, under the issue authorized for them, and must not
be run again. Their results are committed under `models/output/tuning/` and
`evaluation/locked_results/`, and the report figures read those files without opening
any outcome.

**Held-out governance.** The season split was fixed before any model was fitted
(D-003). The model, its inputs and the test code were frozen and pinned by hash
before the 2025 run (D-012, signed off as recorded in D-013), and the 2026 check was
authorized separately (D-014). Each run left a receipt with the hashes of its inputs
and outputs.^[`evaluation/locked_receipts/test.json` and `transfer.json`;
authorizations in `evaluation/locked_authorization.json` and
`transfer_authorization.json`.]

**Checks that anyone can rerun.** The automated tests cover the models, the simulator,
the evaluation code, the locked-run safeguards, the figures, two extensions and the
sensitivity checks: `python -m pytest -q`
passed 64 tests and skipped 1 on November 29. A rebuild from the raw snapshot on
November 28 reproduced `pairs.csv`, `no_response.csv` and `tuning_candidates.csv`
byte for byte.

**R code.** The interactive view is an R Shiny app in `demo/`. Run it with
`Rscript -e "shiny::runApp('demo', launch.browser=TRUE)"` and test it with
`Rscript --vanilla demo/test_app.R`. It reads only the shared data tables and fits
nothing at start-up.

**Software.** Python packages and versions are listed in `requirements.txt`. The
report is built with pandoc from `report/sections/`, using the Word styles in
`report/reference.docx`.
