"""Print figures for the simulation section of the report (extension 7, #24).

    python models/simulation_figures.py <F1_Pit_Wall_2018_2026>

Status: assumption-based illustration, training seasons 2018-2023 only. The simulator is
built from the fitted window, so these figures show what the window implies over many
races. They are not evidence for it.

- ``report_monte_carlo_500.png``: 500 simulated pit cycles at a 1 s and a 3 s gap
  (rival stays out one more lap, normal stop), drawn exactly as ``simulate.py`` draws
  them: coefficients from their estimated uncertainty, a real training pit cycle for the
  other features, a race effect, then the outcome. Both gaps share the same draws.
- ``report_replay_cycle.png``: one real training pit cycle from ``replays.json``, the
  chaser's lead at the end of every lap from the recorded lap times. The raw snapshot is
  read for that one race only, and its path is an argument; nothing from it is committed
  except the figure.
- ``report_figures.json``: every number shown in the two figures.

The pairs file is loaded with ``splits=("train",)`` through ``simulate.load_training``.
No 2024 to 2026 row is read.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402
import numpy as np  # noqa: E402
import pandas as pd  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "models"))
import simulate as sim  # noqa: E402

OUTCOME = "success_common_h3"
REPLAY = "2021_17:max_verstappen:10:hamilton:13"
GAPS = (1.0, 3.0)
GROUP = "d1"
DRAWS = 500
SEED = 355

INK, INK2, MUTED, GRID = "#1f2328", "#57606a", "#8c959f", "#e5e7eb"
HELD, LOST, BAR = "#2a78d6", "#eb6834", "#9db7d5"
CODES = {"max_verstappen": "VER", "hamilton": "HAM"}

plt.rcParams.update({
    "font.size": 10, "axes.edgecolor": MUTED, "axes.labelcolor": INK2, "xtick.color": INK2,
    "ytick.color": INK2, "axes.spines.top": False, "axes.spines.right": False,
    "figure.facecolor": "white", "axes.facecolor": "white", "savefig.dpi": 200,
})


def monte_carlo(m, train):
    """p and outcome for DRAWS pit cycles at each gap, with common random numbers."""
    rng = np.random.default_rng(SEED)
    ctx, _ = sim.context_matrix(m, train)
    excess = float(train[sim.EXCESS].median())
    B, S, _, _ = sim.param_draws(m, DRAWS, rng)
    ctx_idx = rng.integers(0, len(ctx), DRAWS)
    z = rng.standard_normal(DRAWS)
    u = rng.random(DRAWS)
    out = {}
    for gap in GAPS:
        Xc = sim.scenario_rows(m, gap, GROUP, excess, ctx)
        out[gap] = sim.simulate_cell(Xc, B, S, ctx_idx, z, u)
    return out


def fig_monte_carlo(runs, grid, path):
    fig, axes = plt.subplots(len(runs), 2, figsize=(8.2, 5.6), gridspec_kw=dict(width_ratios=[1, 1.25]))
    cols, rows = 25, DRAWS // 25
    xs, ys = np.meshgrid(np.arange(cols), np.arange(rows)[::-1])
    for i, ((gap, (p, y)), (ax_d, ax_h)) in enumerate(zip(runs.items(), axes)):
        order = np.argsort(~y, kind="stable")
        colours = np.where(y[order], HELD, LOST)
        ax_d.scatter(xs.ravel(), ys.ravel(), c=colours, s=17, linewidths=0)
        ax_d.set_aspect("equal")
        ax_d.axis("off")
        ref = grid[(grid.delay_group == GROUP) & (grid.gap_sec == gap) & (grid.extra_pit_sec == 0)].iloc[0]
        ax_d.set_title(f"{gap:.0f} s gap: held in {y.sum()} of {DRAWS} ({y.mean():.0%})",
                       loc="left", fontsize=10, color=INK)
        ax_d.text(0, -1.6, f"4,000-cycle run in scenario_grid.csv: {ref.success_rate:.0%}",
                  fontsize=8, color=MUTED, va="top")

        ax_h.hist(p * 100, bins=np.arange(0, 101, 5), color=BAR, edgecolor="white")
        ax_h.axvline(p.mean() * 100, color=INK, linewidth=1.2, linestyle="--")
        ax_h.annotate(f"mean {p.mean():.0%}", (p.mean() * 100, 1), xycoords=("data", "axes fraction"),
                      xytext=(0, 3), textcoords="offset points", ha="center", va="bottom", fontsize=8.5, color=INK)
        ax_h.set_xlim(0, 100)
        ax_h.set_yticks([])
        ax_h.spines["left"].set_visible(False)
        ax_h.set_xticks([0, 25, 50, 75, 100], ["0%", "25%", "50%", "75%", "100%"])
        if i == 0:
            ax_h.text(0, 1.16, f"Predicted chance across the {DRAWS} cycles", transform=ax_h.transAxes,
                      fontsize=9, color=INK2)
    axes[-1, 1].set_xlabel("Chance the undercut holds")
    handles = [plt.Line2D([], [], marker="o", color=c, linestyle="", markersize=6, label=lab)
               for c, lab in ((HELD, "Undercut held, three laps after the common lap"),
                              (LOST, "Rival kept the place"))]
    fig.legend(handles=handles, loc="lower left", ncol=2, frameon=False, fontsize=8.5,
               bbox_to_anchor=(0.02, 0.0))
    fig.tight_layout(rect=(0, 0.05, 1, 1))
    fig.savefig(path)
    plt.close(fig)


def recorded_gaps(raw: Path, rec: pd.Series) -> pd.DataFrame:
    """Chaser's lead (seconds, positive = chaser ahead) at the end of each lap, one race only."""
    if not 2018 <= int(rec.year) <= 2023:
        raise SystemExit("refusing to run: the replay must be a training race")
    laps = pd.read_csv(raw / "all_laps_enriched.csv", usecols=["year", "round", "DriverId", "LapNumber", "Time_sec"],
                       dtype={"DriverId": str}, low_memory=False)
    laps = laps[(laps.year == rec.year) & (laps["round"] == rec["round"]) & laps.DriverId.isin([rec.chaser, rec.leader])]
    t = laps.pivot_table(index="LapNumber", columns="DriverId", values="Time_sec")
    t.index = t.index.astype(int)
    return (t[rec.leader] - t[rec.chaser]).rename("lead_sec").to_frame()


def fig_replay(gaps, rec, p_before, path):
    c, l = CODES.get(rec.chaser, rec.chaser), CODES.get(rec.leader, rec.leader)
    lo, hi = int(rec.ref_lap) - 4, int(rec.common_lap) + 4
    g = gaps.loc[lo:hi, "lead_sec"]
    check = range(int(rec.common_lap), int(rec.common_lap) + 4)
    fig, ax = plt.subplots(figsize=(8.2, 3.9))
    ax.axvspan(check.start - 0.4, check.stop - 0.6, color="#dbe8f7", zorder=0)
    verdict = "yes, the undercut held" if (g.loc[list(check)] > 0).all() else "no"
    ax.text(check.start - 0.3, -6, f"Check from the common lap\n({check.start}) to lap {check.stop - 1}:\n"
            f"ahead at every lap end?\n{verdict}", fontsize=8.5, color=INK2, va="top")
    ax.axhline(0, color=INK, linewidth=0.8)
    ax.plot(g.index, g.values, color=MUTED, linewidth=1.2, zorder=2)
    inside = g.index.isin(check)
    ax.scatter(g.index[~inside], g.values[~inside], color=INK2, s=22, zorder=3)
    ax.scatter(g.index[inside], g.values[inside], color=HELD, s=34, zorder=4)
    for lap, who, side in ((int(rec.chaser_stop_lap), c, "right"), (int(rec.leader_stop_lap), l, "left")):
        ax.axvline(lap + 0.5, color=MUTED, linewidth=0.8, linestyle=":")
        ax.text(lap + (0.4 if side == "right" else 0.6), -21.5, f"{who} stops\n(in-lap {lap})", fontsize=8.5,
                color=INK2, va="bottom", ha=side)
    first = g.loc[int(rec.ref_lap)]
    ax.annotate(f"{c} {abs(first):.1f} s behind {l}\nbefore the stops", (int(rec.ref_lap), first),
                xytext=(-8, 16), textcoords="offset points", ha="right", fontsize=8.5, color=INK)
    after = g.loc[int(rec.comparison_lap)]
    ax.annotate(f"{c} {after:.1f} s ahead\nafter both stops", (int(rec.comparison_lap), after),
                xytext=(8, 10), textcoords="offset points", fontsize=8.5, color=INK)
    ax.set_xlim(lo - 0.5, hi + 0.5)
    ax.set_ylim(-22, 13)
    ax.set_xticks(range(lo, hi + 1))
    ax.set_xlabel("Lap")
    ax.set_ylabel(f"{c}'s lead over {l} (s)")
    ax.grid(axis="y", color=GRID)
    ax.set_title(f"{int(rec.year)} United States Grand Prix: {c} stops first, {l} waits "
                 f"{int(rec.delay)} laps. Model chance before the stop: {p_before:.0%}",
                 loc="left", fontsize=9.5, color=INK)
    fig.tight_layout()
    fig.savefig(path)
    plt.close(fig)
    return g


def main(argv=None):
    cli = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    cli.add_argument("raw", type=Path, help="path to the raw F1_Pit_Wall_2018_2026 snapshot (never committed)")
    cli.add_argument("--pairs", type=Path, default=ROOT / "data/derived/pairs.csv")
    cli.add_argument("--out", type=Path, default=ROOT / "models/output/simulation")
    a = cli.parse_args(argv)

    train = sim.load_training(a.pairs)
    m = sim.fit_model(train, OUTCOME)
    grid = pd.read_csv(a.out / "scenario_grid.csv")

    runs = monte_carlo(m, train)
    fig_monte_carlo(runs, grid, a.out / "report_monte_carlo_500.png")

    replays = {r["battle_id"]: r for r in json.loads((a.out / "replays.json").read_text())}
    rec = train.set_index("battle_id").loc[REPLAY].copy()
    rec["battle_id"] = REPLAY
    gaps = recorded_gaps(a.raw, rec)
    shown = fig_replay(gaps, rec, replays[REPLAY]["model_p"], a.out / "report_replay_cycle.png")

    summary = {
        "status": "assumption-based illustration, training seasons 2018-2023",
        "model": m.spec.model_id, "outcome": OUTCOME, "pairs": m.n, "races": m.races,
        "monte_carlo": {"draws": DRAWS, "seed": SEED, "delay_group": GROUP, "extra_pit_sec": 0,
                        "gaps": {f"{gap:.1f}": dict(held=int(y.sum()), rate=round(float(y.mean()), 4),
                                                    mean_p=round(float(p.mean()), 4),
                                                    p05=round(float(np.quantile(p, 0.05)), 4),
                                                    p95=round(float(np.quantile(p, 0.95)), 4))
                                 for gap, (p, y) in runs.items()}},
        "replay": {"battle_id": REPLAY, "model_p": round(replays[REPLAY]["model_p"], 4),
                   "outcome": int(rec[OUTCOME]), "common_lap": int(rec.common_lap),
                   "lead_sec_by_lap": {int(k): round(float(v), 3) for k, v in shown.items()}},
    }
    (a.out / "report_figures.json").write_text(json.dumps(summary, indent=1) + "\n")
    print(json.dumps(summary["monte_carlo"]["gaps"], indent=1))
    return 0


if __name__ == "__main__":
    sys.exit(main())
