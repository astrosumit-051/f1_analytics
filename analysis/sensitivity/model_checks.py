"""Where final_v1 breaks down: training-season checks behind issue #76 (Dec 10, 2026).

    python analysis/sensitivity/model_checks.py [--pairs data/derived/pairs.csv]
        [--out analysis/sensitivity/output] [--resamples 2000] [--seed 355]

Outcomes are read for the 2018-2023 training seasons only. For 2024-2026 the script
counts the share of core pairs with two or more cars between, a feature known at the end
of ref_lap; every outcome column is dropped from those rows first. Nothing here changes,
refits or rescores the frozen models or the locked results.

Writes to --out:
- model_checks_cv.csv: leave-one-season-out log loss, Brier score and calibration slope
  for the gap-only curve, gap + delay, gap + delay + recent pace, primary_v1 and
  final_v1, with a whole-race bootstrap interval for the log-loss difference against
  final_v1. A calibration slope below 1 means the predictions are too extreme.
- model_checks_feature_evidence.csv: final_v1 coefficients (per SD) with 95% intervals,
  the likelihood-ratio test of each feature added alone to gap + delay, a nested test of
  band indicators added to the straight line (both with gap + delay), and a verdict.
- model_checks_bins.csv: training pairs and success rate in five equal-count bands of
  the gap and each continuous feature (0, 1, 2, 3+ for the two car counts).
- model_checks_cars_between.csv: training pairs and success rate by cars between (0, 1,
  2+) and gap band, plus the most cars between seen in each gap band.
- model_checks_season_drift.csv: observed success rate per training season and the mean
  leave-one-season-out prediction of final_v1 and the gap-only curve; cars-between mix
  per split (features only).
- model_checks.json: headline numbers.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

import numpy as np
import pandas as pd
from scipy import stats
from scipy.optimize import minimize
from scipy.special import logit

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from window_checks import ROOT, FEATURES, training_core, outcome_free  # noqa: E402
from core import SPECS, Spec, fit  # noqa: E402

OUTCOME = "success_h3"
CV_MODELS = {
    "baseline_gap_v1": SPECS["baseline_gap_v1"],
    "gap_delay_plain": Spec("gap_delay_plain", delay_terms=True),
    "gap_delay_pace_plain": Spec("gap_delay_pace_plain", numeric=("recent_pace_diff_sec",), delay_terms=True),
    "primary_v1": SPECS["primary_v1"],
    "final_v1": SPECS["final_v1"],
}
GAP_BANDS = [0, 1, 2, 3, 4, 6]


def log_loss(y, p):
    p = np.clip(p, 1e-9, 1 - 1e-9)
    return float(-np.mean(y * np.log(p) + (1 - y) * np.log(1 - p)))


def calibration_slope(y, p):
    lp = logit(np.clip(p, 1e-9, 1 - 1e-9))
    f = lambda b: -np.sum(y * (b[0] + b[1] * lp) - np.logaddexp(0, b[0] + b[1] * lp))
    return float(minimize(f, [0.0, 1.0]).x[1])


def season_cv(d, resamples, seed):
    y = d[OUTCOME].to_numpy(float)
    preds = {}
    for mid, spec in CV_MODELS.items():
        q = np.full(len(d), np.nan)
        for year in sorted(d.year.unique()):
            held = d.year.eq(year).to_numpy()
            q[held] = fit(spec, d[~held], OUTCOME).predict(d[held])
        preds[mid] = q
    races = d.event_id.to_numpy()
    uniq = np.unique(races)
    idx = {r: np.flatnonzero(races == r) for r in uniq}
    rng = np.random.default_rng(seed)
    draws = [np.concatenate([idx[r] for r in rng.choice(uniq, len(uniq), replace=True)]) for _ in range(resamples)]
    rows = []
    for mid, q in preds.items():
        diff = [log_loss(y[i], q[i]) - log_loss(y[i], preds["final_v1"][i]) for i in draws]
        rows.append(dict(model_id=mid, parameters=int(len(fit(CV_MODELS[mid], d, OUTCOME).beta)
                                                      + CV_MODELS[mid].random_intercept),
                         pairs=len(d), races=len(uniq), log_loss=log_loss(y, q), brier=float(np.mean((q - y) ** 2)),
                         calibration_slope=calibration_slope(y, q),
                         log_loss_minus_final=log_loss(y, q) - log_loss(y, preds["final_v1"]),
                         diff_lo=float(np.quantile(diff, 0.025)), diff_hi=float(np.quantile(diff, 0.975)),
                         resamples=resamples, seed=seed))
    return pd.DataFrame(rows), preds


def bands(d, col):
    v = pd.to_numeric(d[col], errors="coerce")
    v = v.fillna(v.median())
    if col in ("cars_between_at_ref", "rejoin_traffic_cars"):
        b = pd.cut(v, [-1, 0, 1, 2, 99], labels=["0", "1", "2", "3+"]).astype(str)
    else:
        b = pd.qcut(v, 5, duplicates="drop").astype(str)
    return v, b


def binned_rates(d):
    rows = []
    for col in ["gap_before_sec"] + FEATURES:
        v, b = bands(d, col)
        t = d.assign(_v=v, _b=b).groupby("_b").agg(lo=("_v", "min"), hi=("_v", "max"), pairs=(OUTCOME, "size"),
                                                    success_rate=(OUTCOME, "mean")).sort_values("lo")
        rows.append(t.reset_index(drop=True).assign(feature=col, band=range(1, len(t) + 1)))
    return pd.concat(rows)[["feature", "band", "lo", "hi", "pairs", "success_rate"]]


def beyond_linear_p(d, col):
    """Departure from a straight line: the linear model against the same model with band
    indicators added (nested), on as many degrees of freedom as the indicators add to
    the rank of the design."""
    v, b = bands(d, col)
    dd = d.assign(_v=v)
    dums = pd.get_dummies(b, prefix="b", drop_first=True).astype(float)
    keep, base = [], np.column_stack([np.ones(len(dd)), v.to_numpy(float)])
    for c in dums.columns:
        trial = np.column_stack([base, dums[c].to_numpy()])
        if np.linalg.matrix_rank(trial) > np.linalg.matrix_rank(base):
            base, keep = trial, keep + [c]
    if not keep:
        return float("nan")
    dd = pd.concat([dd, dums[keep]], axis=1)
    lin = fit(Spec("l", numeric=("_v",), delay_terms=True), dd, OUTCOME)
    both = fit(Spec("lb", numeric=("_v",) + tuple(keep), delay_terms=True), dd, OUTCOME)
    lr = max(2 * (both.loglik - lin.loglik), 0.0)
    return float(stats.chi2.sf(lr, len(keep)))


def feature_evidence(d):
    final = fit(SPECS["final_v1"], d, OUTCOME)
    co = final.coefficients().set_index("term")
    base = fit(Spec("gd", delay_terms=True), d, OUTCOME)
    rows = []
    for c in FEATURES:
        alone = fit(Spec("gdx", numeric=(c,), delay_terms=True), d, OUTCOME)
        lr = 2 * (alone.loglik - base.loglik)
        est, se = co.loc[f"{c}_z", "estimate"], co.loc[f"{c}_z", "std_error"]
        lo, hi = est - 1.96 * se, est + 1.96 * se
        if c == "cars_between_at_ref":
            verdict = "real but a step at 2 cars, not a steady trend"
        elif lo > 0 or hi < 0:
            verdict = "holds up"
        else:
            verdict = "not confirmed"
        rows.append(dict(feature=c, estimate_per_sd=est, std_error=se, lo95=lo, hi95=hi,
                         alone_lr=lr, alone_p=float(stats.chi2.sf(lr, 1)),
                         bands_beyond_linear_p=beyond_linear_p(d, c), verdict=verdict))
    return pd.DataFrame(rows)


def cars_between_table(d):
    t = d.assign(cars=pd.cut(d.cars_between_at_ref, [-1, 0, 1, 99], labels=["0", "1", "2+"]),
                 gap_band=pd.cut(d.gap_before_sec, GAP_BANDS).astype(str))
    out = t.groupby(["cars", "gap_band"], observed=True)[OUTCOME].agg(pairs="size", success_rate="mean").reset_index()
    most = t.groupby("gap_band", observed=True).cars_between_at_ref.max().rename("max_cars_between_in_band")
    return out.merge(most, on="gap_band")


def season_drift(d, preds, pairs):
    rows = []
    for year, g in d.groupby("year"):
        m = d.year.eq(year).to_numpy()
        rows.append(dict(split="train", season=int(year), pairs=len(g), observed=g[OUTCOME].mean(),
                         final_v1_loso=preds["final_v1"][m].mean(), gap_only_loso=preds["baseline_gap_v1"][m].mean(),
                         share_two_plus_cars_between=float((g.cars_between_at_ref >= 2).mean())))
    held = outcome_free(pairs)
    for split, g in held.groupby("split"):
        rows.append(dict(split=split, season=int(g.year.min()), pairs=len(g),
                         share_two_plus_cars_between=float((g.cars_between_at_ref >= 2).mean())))
    train_all = training_core(pairs)
    rows.append(dict(split="train_all_core", season=np.nan, pairs=len(train_all),
                     share_two_plus_cars_between=float((train_all.cars_between_at_ref >= 2).mean())))
    return pd.DataFrame(rows)


def main(argv=None):
    cli = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    cli.add_argument("--pairs", type=Path, default=ROOT / "data/derived/pairs.csv")
    cli.add_argument("--out", type=Path, default=HERE / "output")
    cli.add_argument("--resamples", type=int, default=2000)
    cli.add_argument("--seed", type=int, default=355)
    a = cli.parse_args(argv)
    pairs = pd.read_csv(a.pairs, dtype={"battle_id": str, "event_id": str})
    d = training_core(pairs).dropna(subset=[OUTCOME])
    a.out.mkdir(parents=True, exist_ok=True)
    cv, preds = season_cv(d, a.resamples, a.seed)
    cv.to_csv(a.out / "model_checks_cv.csv", index=False)
    ev = feature_evidence(d)
    ev.to_csv(a.out / "model_checks_feature_evidence.csv", index=False)
    binned_rates(d).to_csv(a.out / "model_checks_bins.csv", index=False)
    cb = cars_between_table(d)
    cb.to_csv(a.out / "model_checks_cars_between.csv", index=False)
    drift = season_drift(d, preds, pairs)
    drift.to_csv(a.out / "model_checks_season_drift.csv", index=False)
    era = fit(Spec("era", delay_terms=True, era=True), d, OUTCOME)
    i = era.design.names.index("post2022")
    final = fit(SPECS["final_v1"], d, OUTCOME)
    (a.out / "model_checks.json").write_text(json.dumps(dict(
        script="analysis/sensitivity/model_checks.py", outcomes_read="train (2018-2023) only", outcome=OUTCOME,
        pairs=len(d), successes=int(d[OUTCOME].sum()), races=int(d.event_id.nunique()),
        final_v1_fixed_effects_excluding_intercept=len(final.beta) - 1,
        successes_per_fixed_effect=round(float(d[OUTCOME].sum()) / (len(final.beta) - 1), 1),
        final_v1_in_sample_log_loss=log_loss(d[OUTCOME].to_numpy(float), final.predict(d)),
        post2022_shift_gap_delay=float(era.beta[i]), post2022_shift_se=float(np.sqrt(era.cov[i, i])),
    ), indent=2) + "\n")
    print(cv.round(4).to_string(index=False))
    print(ev.round(3).to_string(index=False))
    print(drift.round(3).to_string(index=False))
    print(cb.round(3).to_string(index=False))


if __name__ == "__main__":
    main()
