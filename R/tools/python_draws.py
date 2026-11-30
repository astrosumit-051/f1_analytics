"""Write the race draws of the committed Python bootstrap runs, for an exact R check.

    python R/tools/python_draws.py [--out R/output/python_draws]

evaluation/bootstrap.py draws races with numpy's default_rng(355). R cannot reproduce
numpy's random stream, so R/05_bootstrap.R uses its own generator by default and its
intervals agree with the Python ones only up to resampling noise. Feeding it these
draws instead (Rscript R/05_bootstrap.R R/output/python_draws) lets R reproduce the
committed intervals exactly, which checks the R code rather than the random numbers.

Reads training rows only, and only whether each outcome is present (to list the races
the Python run sampled from); it computes no rate or score.
"""
import argparse
from pathlib import Path

import numpy as np
import pandas as pd

ROOT = Path(__file__).resolve().parents[2]

cli = argparse.ArgumentParser(description=__doc__.splitlines()[0])
cli.add_argument("--out", type=Path, default=ROOT / "R/output/python_draws")
cli.add_argument("--resamples", type=int, default=1000)
cli.add_argument("--seed", type=int, default=355)
a = cli.parse_args()
pairs = pd.read_csv(ROOT / "data/derived/pairs.csv", dtype={"event_id": str})
core = pairs[pairs.split.eq("train") & pairs.in_core.eq(1)]
a.out.mkdir(parents=True, exist_ok=True)
for outcome in ("success_common_h3", "success_h3"):
    races = sorted(core.loc[core[outcome].notna(), "event_id"].unique())   # groupby order
    rng = np.random.default_rng(a.seed)
    rows = [(d + 1, i + 1, race) for d in range(a.resamples)
            for i, race in enumerate(rng.choice(races, size=len(races), replace=True))]
    name = outcome.replace("success_", "")
    pd.DataFrame(rows, columns=["draw", "position", "event_id"]).to_csv(a.out / f"draws_{name}.csv", index=False)
    print(f"{name}: {a.resamples} draws of {len(races)} races")
