# Data

The source is the F1 Pit Wall snapshot of November 12, 2026: 213,132 driver laps from
193 Grands Prix (2018 to the 2026 race in Brazil) and 6,767 matched pit stops. Each lap
has its time, position, track status, compound, tyre age and weather. The raw files
are not in the repository, but their SHA-256 hashes are, and every derived table is
rebuilt from them by the pipeline. A rebuild on November 28 reproduced the three
derived tables byte for byte.^[Hashes: `data/raw_snapshot.sha256`. Pipeline:
`pipeline/build_pairs.py`, `pipeline/features.py` and `pipeline/candidates.py`.
Rebuilt tables: `pairs.csv`, `no_response.csv` and `tuning_candidates.csv`. Python
packages: `requirements.txt`.]

A coverage audit, run before any model was fitted, rebuilt every pit-cycle pair from
the lap and stop tables and reproduced all 354 battles in the original export, which
checks the gap and stop logic.^[`analysis/coverage/`.] Seasons before 2018 were ruled
out: the public historical source has lap times and stops but no compounds, tyre age,
track status or rain, so clean windows cannot be built.

The seasons were split by race and fixed in advance:^[Decision D-003.]

| Seasons | Role |
| --- | --- |
| 2018 to 2023 | Training |
| 2024 | Model selection |
| 2025 | Locked test, used once |
| 2026 | Descriptive check under the new regulations |

Table: How the seasons are used.
