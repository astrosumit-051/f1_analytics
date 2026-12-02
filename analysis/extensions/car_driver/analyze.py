"""Extension 8 (issue #66): do car and driver strength change the undercut chance?

    python analysis/extensions/car_driver/strength.py <raw folder>   # measures first
    python analysis/extensions/car_driver/analyze.py [--pairs data/derived/pairs.csv]

Training seasons 2018-2023 only. No 2024-2026 outcome is read, and `final_v1` is not
changed: every model here is fitted for this extension alone.

Each strength measure enters as chaser minus leader, so a negative value means the
chaser's car (or the chaser, against their own teammate) has been the faster one.

Outputs (output/):
- pair_features.csv: the measures for each core training pair (no outcomes).
- cv_scores.csv: leave-one-season-out cross-validation on the 2018-2023 core pairs.
  Each model is final_v1 plus one or two measures; log loss on the held-out season,
  pooled, and the difference from final_v1 with a 95% whole-race bootstrap range of
  the paired differences (2,000 draws, seed 355). Model-based, training seasons.
- coefficients.csv: each measure's coefficient (per training SD) when added to
  final_v1 and fitted on all core training pairs, with the race SD. Model-based.
- crossings.csv: where the window closes (50% and 25%) at the training medians when
  the chaser's car is equal, 0.5% faster or 0.5% slower over the last five races
  (final_v1 + car_pace5_era). Assumption-based: the slope is the same at every gap.
- observed_by_band.csv: observed success by car-pace and driver-pace band, with
  Wilson 95% intervals. Descriptive.
- context.csv: the median car-pace gap within undercut pairs against two teams of the
  same race picked at random. Descriptive.
The headline car measure is car_pace5_era (reset at the 2022 rule change), chosen
because pace from the old cars says little about the new ones; the carried-over
version is reported beside it.
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

import numpy as np
import pandas as pd

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(ROOT / "models"))
sys.path.insert(0, str(ROOT))
from core import SPECS, Spec, fit  # noqa: E402
from build_outputs import grid_profile  # noqa: E402
from evaluation.evaluate import crossing  # noqa: E402

CAR = ["car_pace5_era", "car_pace5", "car_grid5_era", "car_grid5", "champ_rank"]
DRIVER = ["drv_tm_pace10", "drv_tm_grid10"]
MEASURES = CAR + DRIVER
OUTCOMES = ("success_h3", "success_common_h3")
HEADLINE = "d_car_pace5_era"
SEED, RESAMPLES = 355, 2000
GROUPS, THRESHOLDS = ("d1", "d23"), (0.5, 0.25)


def models() -> dict[str, Spec]:
    base = SPECS["final_v1"]
    out = {"final_v1": base}
    for m in MEASURES:
        out[f"final_v1 + d_{m}"] = Spec(f"final_v1 + d_{m}", numeric=base.numeric + (f"d_{m}",),
                                        delay_terms=True, random_intercept=True)
    out["final_v1 + d_car_pace5_era + d_drv_tm_pace10"] = Spec(
        "final_v1 + d_car_pace5_era + d_drv_tm_pace10", numeric=base.numeric + ("d_car_pace5_era", "d_drv_tm_pace10"),
        delay_terms=True, random_intercept=True)
    return out


def pair_features(train: pd.DataFrame, team: pd.DataFrame, driver: pd.DataFrame) -> pd.DataFrame:
    per_driver = driver[["event_id", "DriverId", "team", *DRIVER]].merge(
        team[["event_id", "team", *CAR]], on=["event_id", "team"], how="left")
    out = train[["battle_id", "event_id", "year", "chaser", "leader"]].copy()
    for side in ("chaser", "leader"):
        s = per_driver.rename(columns={"DriverId": side, "team": f"{side}_team", **{m: f"{side}_{m}" for m in MEASURES}})
        out = out.merge(s, on=["event_id", side], how="left")
    for m in MEASURES:
        out[f"d_{m}"] = out[f"chaser_{m}"] - out[f"leader_{m}"]
    return out


def log_loss(y, q):
    q = np.clip(np.asarray(q, float), 1e-15, 1 - 1e-15)
    return -(y * np.log(q) + (1 - y) * np.log(1 - q))


def cross_validate(train: pd.DataFrame, specs: dict[str, Spec]) -> pd.DataFrame:
    rows = []
    for outcome in OUTCOMES:
        d = train.dropna(subset=[outcome])
        pred = {m: pd.Series(np.nan, index=d.index) for m in specs}
        for year in sorted(d.year.unique()):
            fit_rows, held = d[d.year != year], d[d.year == year]
            for m, spec in specs.items():
                pred[m].loc[held.index] = fit(spec, fit_rows, outcome).predict(held)
        y = d[outcome].to_numpy(float)
        races = np.sort(d.event_id.unique())
        race_of = pd.Categorical(d.event_id, categories=races).codes
        weights = np.random.default_rng(SEED).multinomial(len(races), np.full(len(races), 1 / len(races)), RESAMPLES)
        losses = {m: log_loss(y, pred[m].to_numpy()) for m in specs}
        for m in specs:
            diff = losses[m] - losses["final_v1"]
            per_race_sum = np.bincount(race_of, diff, len(races))
            per_race_n = np.bincount(race_of, minlength=len(races))
            boot = (weights @ per_race_sum) / (weights @ per_race_n)
            rows.append(dict(outcome=outcome, model=m, pairs=len(d), races=len(races), log_loss=losses[m].mean(),
                             minus_final_v1=diff.mean(), diff_lo=np.quantile(boot, 0.025),
                             diff_hi=np.quantile(boot, 0.975), resamples=RESAMPLES, seed=SEED))
    return pd.DataFrame(rows)


def coefficients(train: pd.DataFrame, specs: dict[str, Spec]) -> pd.DataFrame:
    rows = []
    for outcome in OUTCOMES:
        d = train.dropna(subset=[outcome])
        for m, spec in specs.items():
            c = fit(spec, d, outcome).coefficients()
            race_sd = float(c.loc[c.term.eq("race_sd"), "estimate"].iloc[0])
            for term in [t for t in spec.numeric if t.startswith("d_")]:
                r = c[c.term.eq(f"{term}_z")].iloc[0]
                rows.append(dict(outcome=outcome, model=m, term=term, estimate_per_sd=r.estimate, std_error=r.std_error,
                                 z=r.estimate / r.std_error, training_sd=float(d[term].std()), race_sd=race_sd))
            if m == "final_v1":
                rows.append(dict(outcome=outcome, model=m, term="none", race_sd=race_sd))
    return pd.DataFrame(rows)


def crossings(train: pd.DataFrame) -> pd.DataFrame:
    spec = models()[f"final_v1 + {HEADLINE}"]
    rows = []
    gaps = np.round(np.arange(1, 61) / 10, 1)
    for outcome in OUTCOMES:
        d = train.dropna(subset=[outcome])
        m = fit(spec, d, outcome)
        for scenario, value in (("cars equal", 0.0), ("chaser car 0.5% faster", -0.5), ("chaser car 0.5% slower", 0.5)):
            for g in GROUPS:
                support = d.loc[d.delay_group.eq(g), "gap_before_sec"]
                grid = gaps[(gaps >= support.min()) & (gaps <= support.max())]
                prof = grid_profile(d, grid, g)
                prof[HEADLINE] = value
                p = m.predict(prof)
                for thr in THRESHOLDS:
                    x, status = crossing(grid, p, thr)
                    rows.append(dict(outcome=outcome, scenario=scenario, d_car_pace5_era=value, delay_group=g,
                                     threshold=thr, crossing_gap_sec=x, status=status,
                                     p_at_1s=float(np.interp(1.0, grid, p)), p_at_2s=float(np.interp(2.0, grid, p))))
    return pd.DataFrame(rows)


def wilson(k, n, z=1.959963984540054):
    if n == 0:
        return np.nan, np.nan
    p = k / n
    centre = (p + z * z / (2 * n)) / (1 + z * z / n)
    half = z * np.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / (1 + z * z / n)
    return centre - half, centre + half


def observed(train: pd.DataFrame) -> pd.DataFrame:
    bands = [("d_car_pace5_era", 0.3, ["chaser car faster by more than 0.3%", "within 0.3%", "chaser car slower by more than 0.3%"]),
             ("d_drv_tm_pace10", 0.2, ["chaser beats teammate by 0.2% more", "within 0.2%", "chaser 0.2% worse against teammate"])]
    rows = []
    for outcome in OUTCOMES:
        d = train.dropna(subset=[outcome])
        for col, cut, labels in bands:
            v = d[col]
            for label, mask in zip(labels, (v < -cut, (v >= -cut) & (v <= cut), v > cut)):
                y = d.loc[mask, outcome]
                k, n = int(y.sum()), int(len(y))
                lo, hi = wilson(k, n)
                rows.append(dict(outcome=outcome, measure=col, band=label, pairs=n, races=d.loc[mask].event_id.nunique(),
                                 successes=k, rate=k / n if n else np.nan, wilson_lo=lo, wilson_hi=hi))
            rows.append(dict(outcome=outcome, measure=col, band="missing", pairs=int(v.isna().sum())))
    return pd.DataFrame(rows)


def context(team: pd.DataFrame, train: pd.DataFrame) -> pd.DataFrame:
    """How far apart the two cars of an undercut pair are, against two teams of the
    same race picked at random (car_pace5_era, every ordered pair of teams)."""
    gaps = []
    for _, g in team.groupby("event_id"):
        v = g.car_pace5_era.dropna().to_numpy()
        d = np.abs(v[:, None] - v[None, :])
        gaps.append(d[~np.eye(len(v), dtype=bool)])
    every = np.concatenate(gaps)
    pairs = train[HEADLINE].abs().dropna()
    return pd.DataFrame([dict(comparison="undercut pairs (core, training)", pairs=len(pairs), median_abs_gap_pct=pairs.median()),
                         dict(comparison="any two teams in the same race", pairs=len(every), median_abs_gap_pct=float(np.median(every)))])


def main(argv=None):
    cli = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    cli.add_argument("--pairs", type=Path, default=ROOT / "data/derived/pairs.csv")
    cli.add_argument("--out", type=Path, default=HERE / "output")
    a = cli.parse_args(argv)
    pairs = pd.read_csv(a.pairs, dtype={"battle_id": str, "event_id": str})
    train = pairs[pairs.split.eq("train") & pairs.in_core.eq(1)].copy()
    assert train.year.between(2018, 2023).all()
    team = pd.read_csv(a.out / "team_race.csv", dtype={"event_id": str})
    driver = pd.read_csv(a.out / "driver_race.csv", dtype={"event_id": str})
    feats = pair_features(train, team, driver)
    assert len(feats) == len(train)
    feats[["battle_id", "event_id", "chaser", "leader", "chaser_team", "leader_team"]
          + [f"d_{m}" for m in MEASURES]].to_csv(a.out / "pair_features.csv", index=False, float_format="%.6f")
    train = train.merge(feats[["battle_id"] + [f"d_{m}" for m in MEASURES]], on="battle_id", how="left")
    specs = models()
    cv = cross_validate(train, specs)
    cv.to_csv(a.out / "cv_scores.csv", index=False, float_format="%.6f")
    coefficients(train, specs).to_csv(a.out / "coefficients.csv", index=False, float_format="%.6f")
    crossings(train).to_csv(a.out / "crossings.csv", index=False, float_format="%.6f")
    observed(train).to_csv(a.out / "observed_by_band.csv", index=False, float_format="%.6f")
    context(team, train).to_csv(a.out / "context.csv", index=False, float_format="%.6f")
    print(cv.round(4).to_string(index=False))


if __name__ == "__main__":
    main()
