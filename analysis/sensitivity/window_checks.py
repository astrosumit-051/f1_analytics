"""Training-season sensitivity checks behind the report (project audit, Nov 28, 2026).

    python analysis/sensitivity/window_checks.py [--pairs data/derived/pairs.csv]
        [--out analysis/sensitivity/output] [--resamples 1000] [--seed 355]

Outcomes are read for the 2018-2023 training seasons only. Rows from 2024-2026 are used
for feature ranges and for the frozen predictions, both of which are known at the end of
ref_lap; every outcome column is dropped from them first. Nothing here refits, rescores
or changes the frozen models or the locked results.

Writes to --out:
- averaged_window.csv, averaged_crossings.csv: the final_v1 window with other features
  at their training medians (the report's curve) and averaged over the real training
  pairs of each delay group, with whole-race bootstrap ranges.
- horizon_window.csv, horizon_crossings.csv, horizon_rates.csv: final_v1 refitted on
  the 0, 3 and 5-lap outcomes over the same training pairs.
- season_cv.csv, season_cv_by_season.csv: leave-one-season-out log loss and Brier score.
- condition_shifts.csv: how the crossings move when one decision-time feature changes.
- feature_support.csv, extreme_predictions.csv: training feature ranges, held-out pairs
  outside them, and the most confident frozen predictions (features only).
- averaged_window.png, horizon_window.png.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

import numpy as np
import pandas as pd

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
sys.path.insert(0, str(ROOT / "models"))
from core import SPECS, Spec, fit  # noqa: E402
from build_outputs import grid_profile  # noqa: E402
from evaluation.evaluate import crossing  # noqa: E402

FEATURES = ["tyre_age_diff", "circuit_pitlane_median_sec", "rejoin_traffic_cars",
            "cars_between_at_ref", "overtaking_difficulty", "recent_pace_diff_sec", "track_temp_c"]
OUTCOME_COLS = ["success_h0", "success_h3", "success_h5", "success_common_h0", "success_common_h3",
                "signed_gap_comparison_sec", "horizon3_status"]
GROUPS = ("d1", "d23")
THRESHOLDS = (0.5, 0.25)
HORIZONS = ("success_h0", "success_h3", "success_h5")


def training_core(pairs: pd.DataFrame) -> pd.DataFrame:
    train = pairs[pairs["in_core"].eq(1) & pairs["split"].eq("train")].copy()
    if train.empty or not train["year"].between(2018, 2023).all():
        raise ValueError("Training core must be 2018-2023 only")
    return train


def outcome_free(pairs: pd.DataFrame) -> pd.DataFrame:
    """Held-out core rows with every outcome column removed."""
    held = pairs[pairs["in_core"].eq(1) & ~pairs["split"].eq("train")]
    return held.drop(columns=[c for c in held.columns if c.startswith("success_") or c in OUTCOME_COLS])


def gap_grid(rows: pd.DataFrame) -> dict[str, np.ndarray]:
    """The evaluation grid: 0.1 s steps inside the observed gaps of each delay group."""
    out = {}
    for g in GROUPS:
        gaps = rows.loc[rows["delay_group"].eq(g), "gap_before_sec"]
        grid = np.round(np.arange(1, 61) / 10, 1)
        out[g] = grid[(grid >= gaps.min()) & (grid <= gaps.max())]
    return out


def curves(model, profile_rows, grid, population):
    """Probability at the median profile of the fitting rows (as evaluation/bootstrap.py
    builds the report's window) and averaged over the real pairs of each delay group."""
    out = {}
    for g in GROUPS:
        gaps = grid[g]
        med = model.predict(grid_profile(profile_rows, gaps, g))
        pop = population[population["delay_group"].eq(g)]
        rep = pop.loc[pop.index.repeat(len(gaps))].copy()
        rep["gap_before_sec"] = np.tile(gaps, len(pop))
        avg = model.predict(rep).reshape(len(pop), len(gaps)).mean(axis=0)
        out[g] = (gaps, med, avg)
    return out


def crossings_of(curve_set):
    rows = []
    for g, (gaps, med, avg) in curve_set.items():
        for thr in THRESHOLDS:
            for label, p in (("medians", med), ("averaged", avg)):
                x, status = crossing(gaps, p, thr)
                rows.append(dict(delay_group=g, threshold=thr, curve=label, crossing_gap_sec=x, status=status))
    return pd.DataFrame(rows)


def resample(rows: pd.DataFrame, rng) -> pd.DataFrame:
    """Whole-race bootstrap; repeated copies of a race get their own random intercept."""
    races = rows["event_id"].unique()
    picked = rng.choice(races, size=len(races), replace=True)
    by_race = {r: g for r, g in rows.groupby("event_id")}
    parts = [by_race[r].assign(event_id=f"{r}#{k}") for k, r in enumerate(picked)]
    return pd.concat(parts, ignore_index=True)


def bootstrap(rows, outcome, grid, population, resamples, seed, spec="final_v1"):
    rng = np.random.default_rng(seed)
    curve_draws, cross_draws, failed = [], [], 0
    for draw in range(resamples):
        sample = resample(rows, rng)
        try:
            m = fit(SPECS[spec], sample, outcome)
            if not m.converged:
                raise RuntimeError("not converged")
        except (ValueError, RuntimeError, FloatingPointError, np.linalg.LinAlgError):
            failed += 1
            continue
        cs = curves(m, sample, grid, population)
        for g, (gaps, med, avg) in cs.items():
            curve_draws.append(pd.DataFrame(dict(draw=draw, delay_group=g, gap_sec=gaps, medians=med, averaged=avg)))
        cross_draws.append(crossings_of(cs).assign(draw=draw))
    return pd.concat(curve_draws), pd.concat(cross_draws), failed


def summarise_crossings(point, draws, failed, resamples, **labels):
    out = []
    for r in point.itertuples():
        d = draws[(draws.delay_group == r.delay_group) & (draws.threshold == r.threshold) & (draws.curve == r.curve)]
        ok = d["crossing_gap_sec"].dropna()
        lo, hi = (ok.quantile([0.025, 0.975]).to_numpy() if len(ok) else (np.nan, np.nan))
        out.append(dict(labels, delay_group=r.delay_group, threshold=r.threshold, curve=r.curve,
                        crossing_gap_sec=r.crossing_gap_sec, lo_sec=lo, hi_sec=hi,
                        draws_with_crossing=len(ok), successful_draws=resamples - failed, failed_draws=failed))
    return pd.DataFrame(out)


def averaged_window(train, resamples, seed):
    grids, crosses = [], []
    for outcome in ("success_common_h3", "success_h3"):
        rows = train.dropna(subset=[outcome])
        grid = gap_grid(rows)
        m = fit(SPECS["final_v1"], rows, outcome)
        point = curves(m, rows, grid, train)
        cdraws, xdraws, failed = bootstrap(rows, outcome, grid, train, resamples, seed)
        for g, (gaps, med, avg) in point.items():
            band = cdraws[cdraws.delay_group.eq(g)].groupby("gap_sec")[["medians", "averaged"]].quantile([0.025, 0.975]).unstack()
            grids.append(pd.DataFrame(dict(outcome=outcome, delay_group=g, gap_sec=gaps, p_medians=med,
                                           p_medians_lo=band[("medians", 0.025)].to_numpy(),
                                           p_medians_hi=band[("medians", 0.975)].to_numpy(), p_averaged=avg,
                                           p_averaged_lo=band[("averaged", 0.025)].to_numpy(),
                                           p_averaged_hi=band[("averaged", 0.975)].to_numpy())))
        crosses.append(summarise_crossings(crossings_of(point), xdraws, failed, resamples, outcome=outcome,
                                           pairs=len(rows), races=rows.event_id.nunique()))
    return pd.concat(grids, ignore_index=True), pd.concat(crosses, ignore_index=True)


def horizon(train, resamples, seed):
    rows = train.dropna(subset=list(HORIZONS))
    grid = gap_grid(rows)
    windows, crosses = [], []
    for outcome in HORIZONS:
        m = fit(SPECS["final_v1"], rows, outcome)
        point = curves(m, rows, grid, rows)
        _, xdraws, failed = bootstrap(rows, outcome, grid, rows, resamples, seed)
        for g, (gaps, med, avg) in point.items():
            windows.append(pd.DataFrame(dict(outcome=outcome, delay_group=g, gap_sec=gaps, p_medians=med)))
        x = summarise_crossings(crossings_of(point), xdraws, failed, resamples, outcome=outcome,
                                pairs=len(rows), races=rows.event_id.nunique())
        crosses.append(x[x.curve.eq("medians")])
        # Each outcome on all of its own complete rows, point estimate only.
        own = train.dropna(subset=[outcome])
        mo = fit(SPECS["final_v1"], own, outcome)
        xo = crossings_of(curves(mo, own, gap_grid(own), own))
        crosses.append(xo[xo.curve.eq("medians")].assign(outcome=outcome, curve="medians_own_rows", pairs=len(own),
                                                         races=own.event_id.nunique()))
    rates = []
    for scope, d in (("all", rows), *((g, rows[rows.delay_group.eq(g)]) for g in GROUPS)):
        rates.append(dict(scope=scope, pairs=len(d), races=d.event_id.nunique(),
                          **{f"rate_{o}": d[o].mean() for o in HORIZONS}))
    h3_known = train.dropna(subset=["success_h3", "success_h0"])
    ahead0 = h3_known[h3_known.success_h0.eq(1)]
    ahead3 = rows[rows.success_h3.eq(1)]
    holding = pd.DataFrame([
        dict(scope="held_h3_given_h0", pairs=len(ahead0), held=int(ahead0.success_h3.sum()),
             share=ahead0.success_h3.mean(), sample="h0 and h3 known"),
        dict(scope="held_h5_given_h3", pairs=len(ahead3), held=int(ahead3.success_h5.sum()),
             share=ahead3.success_h5.mean(), sample="h0, h3 and h5 known"),
    ])
    complete = pd.DataFrame([dict(scope=f"complete_{o}", pairs=int(train[o].notna().sum())) for o in HORIZONS])
    return (pd.concat(windows, ignore_index=True), pd.concat(crosses, ignore_index=True),
            pd.concat([pd.DataFrame(rates), holding, complete], ignore_index=True))


def log_loss(y, q):
    q = np.clip(q, 1e-15, 1 - 1e-15)
    return float(np.mean(-(y * np.log(q) + (1 - y) * np.log(1 - q))))


def season_cv(train, resamples, seed):
    specs = dict(SPECS)
    specs["gap_delay_plain_v1"] = Spec("gap_delay_plain_v1", delay_terms=True)
    specs["gap_delay_v1"] = Spec("gap_delay_v1", delay_terms=True, random_intercept=True)
    models = ["baseline_gap_v1", "gap_delay_plain_v1", "gap_delay_v1", "primary_v1", "final_v1"]
    pooled, by_season = [], []
    for outcome in ("success_h3", "success_common_h3"):
        d = train.dropna(subset=[outcome]).copy()
        for mid in models:
            d[mid] = np.nan
            for year in sorted(d.year.unique()):
                fit_rows, test_rows = d[d.year.ne(year)], d[d.year.eq(year)]
                d.loc[test_rows.index, mid] = fit(specs[mid], fit_rows, outcome).predict(test_rows)
        y = d[outcome].to_numpy(float)
        races = d.event_id.to_numpy()
        uniq = np.unique(races)
        rng = np.random.default_rng(seed)
        idx = {r: np.flatnonzero(races == r) for r in uniq}
        draws = [np.concatenate([idx[r] for r in rng.choice(uniq, len(uniq), replace=True)]) for _ in range(resamples)]
        base_ll = log_loss(y, d["baseline_gap_v1"].to_numpy())
        base_br = float(np.mean((d["baseline_gap_v1"].to_numpy() - y) ** 2))
        for mid in models:
            q = d[mid].to_numpy()
            diff = [log_loss(y[i], q[i]) - log_loss(y[i], d["baseline_gap_v1"].to_numpy()[i]) for i in draws]
            ll, br = log_loss(y, q), float(np.mean((q - y) ** 2))
            pooled.append(dict(outcome=outcome, model_id=mid, pairs=len(d), races=len(uniq), observed_rate=y.mean(),
                               mean_prediction=q.mean(), log_loss=ll, brier=br, log_loss_minus_baseline=ll - base_ll,
                               brier_minus_baseline=br - base_br, diff_lo=np.quantile(diff, 0.025),
                               diff_hi=np.quantile(diff, 0.975), resamples=resamples, seed=seed))
        for year, g in d.groupby("year"):
            yy = g[outcome].to_numpy(float)
            by_season.append(dict(outcome=outcome, held_out_season=int(year), pairs=len(g), races=g.event_id.nunique(),
                                  **{mid: log_loss(yy, g[mid].to_numpy()) for mid in models}))
    return pd.DataFrame(pooled), pd.DataFrame(by_season)


def condition_shifts(train):
    """Crossings at the median profile when one decision-time feature is moved."""
    sd = {c: float(pd.to_numeric(train[c], errors="coerce").std()) for c in FEATURES}
    med = {c: float(pd.to_numeric(train.dropna(subset=["success_common_h3"])[c], errors="coerce").median())
           for c in FEATURES}
    scenarios = [("training medians", None, None),
                 ("one car between", "cars_between_at_ref", 1), ("two cars between", "cars_between_at_ref", 2),
                 ("chaser 0.5 s/lap slower", "recent_pace_diff_sec", med["recent_pace_diff_sec"] + 0.5),
                 ("chaser 0.5 s/lap faster", "recent_pace_diff_sec", med["recent_pace_diff_sec"] - 0.5),
                 ("chaser tyres 5 laps older", "tyre_age_diff", 5), ("chaser tyres 5 laps younger", "tyre_age_diff", -5),
                 ("track 10 C hotter", "track_temp_c", med["track_temp_c"] + 10),
                 ("track 10 C cooler", "track_temp_c", med["track_temp_c"] - 10),
                 ("one projected rejoin car", "rejoin_traffic_cars", 1),
                 ("pit lane 3 s longer", "circuit_pitlane_median_sec", med["circuit_pitlane_median_sec"] + 3),
                 ("overtaking 1 SD harder", "overtaking_difficulty",
                  med["overtaking_difficulty"] + sd["overtaking_difficulty"])]
    rows, coefs = [], []
    for outcome in ("success_common_h3", "success_h3"):
        fit_rows = train.dropna(subset=[outcome])
        m = fit(SPECS["final_v1"], fit_rows, outcome)
        c = m.coefficients().assign(outcome=outcome)
        c["z"] = c.estimate / c.std_error
        coefs.append(c)
        grid = gap_grid(fit_rows)
        for name, col, value in scenarios:
            for g in GROUPS:
                prof = grid_profile(fit_rows, grid[g], g)
                if col:
                    prof[col] = value
                p = m.predict(prof)
                at2 = float(np.interp(2.0, grid[g], p))
                for thr in THRESHOLDS:
                    x, status = crossing(grid[g], p, thr)
                    rows.append(dict(outcome=outcome, scenario=name, feature=col or "", value=value if col else np.nan,
                                     delay_group=g, threshold=thr, crossing_gap_sec=x, status=status, p_at_2s=at2))
    sds = pd.DataFrame([dict(term=c, training_sd=sd[c], training_median=med[c]) for c in FEATURES])
    coefs = pd.concat(coefs, ignore_index=True).merge(sds, on="term", how="left")
    return pd.DataFrame(rows), coefs


def feature_support(pairs, train):
    held = outcome_free(pairs)
    rows = []
    for c in FEATURES:
        t = pd.to_numeric(train[c], errors="coerce")
        lo, hi, mu, sd = t.min(), t.max(), t.mean(), t.std()
        for split in ("tune", "test", "transfer"):
            v = pd.to_numeric(held.loc[held.split.eq(split), c], errors="coerce").dropna()
            rows.append(dict(feature=c, train_min=lo, train_max=hi, train_mean=mu, train_sd=sd,
                             train_q25=t.quantile(.25), train_median=t.median(), train_q75=t.quantile(.75),
                             split=split, core_pairs=len(v), outside_train_range=int(((v < lo) | (v > hi)).sum()),
                             max_abs_z=float(((v - mu).abs() / sd).max()) if len(v) else np.nan))
    return pd.DataFrame(rows)


def extreme_predictions(pairs, train, frozen_predictions):
    """The most confident frozen final_v1 predictions per held-out season (no outcomes)."""
    held = outcome_free(pairs)
    pred = frozen_predictions[frozen_predictions.model_id.eq("final_v1") & frozen_predictions.outcome.eq("success_h3")
                              & frozen_predictions.split.isin(["test", "transfer"])]
    top = pred.sort_values("p_success", ascending=False).groupby("split").head(2)
    out = top.merge(held[["battle_id", "gap_before_sec", "delay_group"] + FEATURES], on="battle_id", how="left")
    for c in FEATURES:
        t = pd.to_numeric(train[c], errors="coerce")
        out[f"{c}_z"] = (out[c] - t.mean()) / t.std()
    return out


def plots(window, horizon_grid, out):
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    colors = {"d1": "#1d5e85", "d23": "#a34229"}
    names = {"d1": "Rival waits 1 lap", "d23": "Rival waits 2-3 laps"}
    fig, axes = plt.subplots(1, 2, figsize=(9, 3.8), sharey=True, layout="constrained")
    w = window[window.outcome.eq("success_common_h3")]
    for ax, g in zip(axes, GROUPS):
        d = w[w.delay_group.eq(g)]
        ax.fill_between(d.gap_sec, d.p_averaged_lo, d.p_averaged_hi, color=colors[g], alpha=0.15, linewidth=0)
        ax.plot(d.gap_sec, d.p_averaged, color=colors[g], lw=2, label="Averaged over real training pairs")
        ax.plot(d.gap_sec, d.p_medians, color=colors[g], lw=1.4, ls="--", label="Training medians (no car between)")
        for thr in THRESHOLDS:
            ax.axhline(thr, color="#8c959f", lw=0.8, ls=":")
        ax.set(title=names[g], xlabel="Starting gap (s)", xlim=(0, 6), ylim=(0, 1))
        ax.title.set_color(colors[g])
    axes[0].set_ylabel("Chance of keeping the place, common lap")
    axes[0].legend(frameon=False, fontsize=8)
    fig.savefig(out / "averaged_window.png", dpi=200)
    plt.close(fig)
    fig, axes = plt.subplots(1, 2, figsize=(9, 3.8), sharey=True, layout="constrained")
    styles = {"success_h0": ("0 laps (later out-lap)", ":"), "success_h3": ("3 laps (primary)", "-"),
              "success_h5": ("5 laps", "--")}
    for ax, g in zip(axes, GROUPS):
        for o, (label, ls) in styles.items():
            d = horizon_grid[horizon_grid.outcome.eq(o) & horizon_grid.delay_group.eq(g)]
            ax.plot(d.gap_sec, d.p_medians, color=colors[g], ls=ls, lw=1.8, label=label)
        for thr in THRESHOLDS:
            ax.axhline(thr, color="#8c959f", lw=0.8, ls=":")
        ax.set(title=names[g], xlabel="Starting gap (s)", xlim=(0, 6), ylim=(0, 1))
        ax.title.set_color(colors[g])
    axes[0].set_ylabel("Chance of keeping the place")
    axes[0].legend(frameon=False, fontsize=8, title="Ahead through", title_fontsize=8)
    fig.savefig(out / "horizon_window.png", dpi=200)
    plt.close(fig)


def main(argv=None):
    cli = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    cli.add_argument("--pairs", type=Path, default=ROOT / "data/derived/pairs.csv")
    cli.add_argument("--frozen-predictions", type=Path, default=ROOT / "data/derived/frozen/predictions.csv")
    cli.add_argument("--out", type=Path, default=Path(__file__).resolve().parent / "output")
    cli.add_argument("--resamples", type=int, default=1000)
    cli.add_argument("--seed", type=int, default=355)
    a = cli.parse_args(argv)
    pairs = pd.read_csv(a.pairs, dtype={"battle_id": str, "event_id": str})
    train = training_core(pairs)
    a.out.mkdir(parents=True, exist_ok=True)
    window, cross = averaged_window(train, a.resamples, a.seed)
    window.to_csv(a.out / "averaged_window.csv", index=False)
    cross.to_csv(a.out / "averaged_crossings.csv", index=False)
    hgrid, hcross, hrates = horizon(train, a.resamples, a.seed)
    hgrid.to_csv(a.out / "horizon_window.csv", index=False)
    hcross.to_csv(a.out / "horizon_crossings.csv", index=False)
    hrates.to_csv(a.out / "horizon_rates.csv", index=False)
    cv, cv_season = season_cv(train, 2000, a.seed)
    cv.to_csv(a.out / "season_cv.csv", index=False)
    cv_season.to_csv(a.out / "season_cv_by_season.csv", index=False)
    shifts, coefs = condition_shifts(train)
    shifts.to_csv(a.out / "condition_shifts.csv", index=False)
    coefs.to_csv(a.out / "condition_coefficients.csv", index=False)
    feature_support(pairs, train).to_csv(a.out / "feature_support.csv", index=False)
    extreme_predictions(pairs, train, pd.read_csv(a.frozen_predictions, dtype={"battle_id": str})).to_csv(
        a.out / "extreme_predictions.csv", index=False)
    plots(window, hgrid, a.out)
    (a.out / "window_checks.json").write_text(json.dumps(dict(
        script="analysis/sensitivity/window_checks.py", outcomes_read="train (2018-2023) only",
        training_core_pairs=len(train), training_races=int(train.event_id.nunique()),
        resamples=a.resamples, seed=a.seed, model="final_v1 (models/core.py), refitted on training rows",
        status="training-season sensitivity; not held-out evidence"), indent=2) + "\n")
    print(cross.round(2).to_string(index=False))
    print(hcross.round(2).to_string(index=False))
    print(hrates.round(3).to_string(index=False))
    print(cv.round(4).to_string(index=False))


if __name__ == "__main__":
    main()
