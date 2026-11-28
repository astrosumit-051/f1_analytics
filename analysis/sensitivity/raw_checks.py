"""Checks that need the raw snapshot (project audit, Nov 28, 2026).

    python analysis/sensitivity/raw_checks.py <F1_Pit_Wall_2018_2026> [--out analysis/sensitivity/output]

The raw folder is never committed; pass its path. Rates of any outcome (success_*,
no-response) are computed on the 2018-2023 training seasons only. For 2024-2026 the
script writes counts of rows by split and reason, which the holdout rules allow.

Writes to --out:
- exclusion_reasons_by_split.csv: why core-eligible pairs (different teams, delay 1-3,
  gap 0-6 s) leave the cohort, with non-green split into local yellows only and safety
  car, VSC or red flag, and timing split into deleted laps and missing times.
- missing_h3_by_split.csv: why core pairs lack the 3-lap outcome, with the same split.
- train_excluded_rates.csv: training only, the immediate outcome (ahead at the later
  out-lap) for core pairs, yellow-only exclusions and deleted-lap exclusions by gap band.
- train_missing_outcomes.csv: training only, missing 3-lap outcomes that are already
  known failures, and the complete-case, two-part and recoded success rates.
- traffic_proxy.csv: training only, projected rejoin traffic (D-006) against the traffic
  met at the end of the out-lap, for several assumed pit losses.
- no_response_rate.csv: training only, how often the rival responded within three laps,
  by stop cycle (D-016).
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

import numpy as np
import pandas as pd

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "pipeline"))
import build_pairs as bp  # noqa: E402
import features as ft  # noqa: E402

SPLITS = ["train", "tune", "test", "transfer"]
BANDS = [0, 2, 4, 6]
BAND_LABELS = ["0-2 s", "2-4 s", "4-6 s"]


def load_laps(raw: Path) -> pd.DataFrame:
    laps = pd.read_csv(raw / "all_laps_enriched.csv", usecols=bp.LAP_COLS,
                       dtype={"TrackStatus": str, "DriverId": str}, low_memory=False)
    laps["event_id"] = laps["year"].astype(str) + "_" + laps["round"].astype(int).map("{:02d}".format)
    laps["LapNumber"] = laps["LapNumber"].astype(int)
    return laps


def lap_flags(lap_index, ev, drivers, lo, hi):
    """Track-status and timing flags over laps lo..hi for the given drivers."""
    status, deleted, generated, no_time = "", False, False, False
    for drv in drivers:
        for k in range(lo, hi + 1):
            try:
                r = lap_index.loc[(ev, drv, k)]
            except KeyError:
                continue
            status += str(r["TrackStatus"])
            deleted |= str(r["Deleted"]) == "True"
            generated |= bool(r["FastF1Generated"])
            no_time |= pd.isna(r["Time_sec"])
    return dict(yellow="2" in status, sc_vsc_red=any(c in status for c in "4567"),
                deleted=deleted, generated=generated, no_time=no_time)


def flag_table(laps: pd.DataFrame, pairs: pd.DataFrame) -> pd.DataFrame:
    elig = pairs[pairs.teammates.eq(0) & pairs.delay.between(1, 3) & pairs.gap_before_sec.gt(0)
                 & pairs.gap_before_sec.le(6)]
    index = laps.set_index(["event_id", "DriverId", "LapNumber"]).sort_index()
    rows = []
    for p in elig.itertuples():
        win = lap_flags(index, p.event_id, (p.chaser, p.leader), p.ref_lap, p.comparison_lap)
        fu = lap_flags(index, p.event_id, (p.chaser, p.leader), p.comparison_lap + 1, p.comparison_lap + 3)
        rows.append(dict(battle_id=p.battle_id, **{f"win_{k}": v for k, v in win.items()},
                         **{f"fu_{k}": v for k, v in fu.items()}))
    flags = pd.DataFrame(rows)
    keep = ["battle_id", "event_id", "split", "exclusion_reason", "in_core", "horizon3_status", "gap_before_sec"]
    out = elig[keep + (["success_h0", "success_h3"])].merge(flags, on="battle_id")
    out["exclusion_detail"] = np.select(
        [out.exclusion_reason.eq("non_green") & ~out.win_sc_vsc_red,
         out.exclusion_reason.eq("non_green"),
         out.exclusion_reason.eq("timing") & (out.win_no_time | out.win_generated),
         out.exclusion_reason.eq("timing")],
        ["non_green: local yellow only", "non_green: safety car, VSC or red",
         "timing: time missing or generated", "timing: deleted lap only"], out.exclusion_reason)
    st = out.horizon3_status
    out["h3_missing_detail"] = np.select(
        [st.eq("ok"), st.eq("neutralised") & ~out.fu_sc_vsc_red, st.eq("neutralised"),
         st.eq("missing_timing") & (out.fu_no_time | out.fu_generated), st.eq("missing_timing")],
        ["ok", "neutralised: local yellow only", "neutralised: safety car, VSC or red",
         "missing_timing: time missing or generated", "missing_timing: deleted lap only"], st)
    return out


def by_split(frame: pd.DataFrame, column: str) -> pd.DataFrame:
    t = pd.crosstab(frame[column], frame["split"]).reindex(columns=SPLITS, fill_value=0)
    t["all"] = t.sum(axis=1)
    return t.reset_index()


def train_rates(flags: pd.DataFrame) -> pd.DataFrame:
    tr = flags[flags.split.eq("train")].dropna(subset=["success_h0"]).copy()
    groups = {"core": tr.in_core.eq(1),
              "excluded: local yellow only": tr.exclusion_detail.eq("non_green: local yellow only"),
              "excluded: deleted lap only": tr.exclusion_detail.eq("timing: deleted lap only")}
    tr["gap_band"] = pd.cut(tr.gap_before_sec, BANDS, labels=BAND_LABELS)
    rows = []
    for name, mask in groups.items():
        d = tr[mask]
        rows.append(dict(group=name, gap_band="all", pairs=len(d), races=d.event_id.nunique(),
                         ahead_at_later_out_lap=d.success_h0.mean()))
        for band, g in d.groupby("gap_band", observed=True):
            rows.append(dict(group=name, gap_band=str(band), pairs=len(g), races=g.event_id.nunique(),
                             ahead_at_later_out_lap=g.success_h0.mean()))
    return pd.DataFrame(rows)


def train_missing(pairs: pd.DataFrame) -> pd.DataFrame:
    tr = pairs[pairs.in_core.eq(1) & pairs.split.eq("train")]
    miss = tr[tr.success_h3.isna()]
    known_fail = miss.success_h0.eq(0)
    complete = tr.dropna(subset=["success_h3"])
    h0 = tr.dropna(subset=["success_h0"])
    hold = complete[complete.success_h0.eq(1)].success_h3.mean()
    recoded = tr.success_h3.where(~(tr.success_h3.isna() & tr.success_h0.eq(0)), 0).dropna()
    return pd.DataFrame([
        dict(quantity="training core pairs", value=len(tr)),
        dict(quantity="missing 3-lap outcome", value=len(miss)),
        dict(quantity="missing but behind at the later out-lap (a known failure)", value=int(known_fail.sum())),
        dict(quantity="missing and ahead at the later out-lap", value=int(miss.success_h0.eq(1).sum())),
        dict(quantity="missing with no immediate outcome either", value=int(miss.success_h0.isna().sum())),
        dict(quantity="complete-case success rate", value=complete.success_h3.mean()),
        dict(quantity="P(ahead at later out-lap), all pairs with it", value=h0.success_h0.mean()),
        dict(quantity="P(stays ahead 3 laps | ahead at later out-lap), complete pairs", value=hold),
        dict(quantity="two-part success rate (product of the two lines above)", value=h0.success_h0.mean() * hold),
        dict(quantity="success rate with known failures recoded to 0", value=recoded.mean()),
    ])


def traffic(raw: Path, pairs: pd.DataFrame) -> pd.DataFrame:
    laps, stops, _ = ft.load(raw)
    core = pairs[pairs.in_core.eq(1) & pairs.split.eq("train")]
    offsets = [0, 2, 4, 6, 8, 10]
    proj = {o: [] for o in offsets}
    obs = []
    for ev_id, grp in core.groupby("event_id"):
        ev = ft.Event(laps[laps.event_id.eq(ev_id)], stops[stops.event_id.eq(ev_id)])
        for p in grp.itertuples():
            try:
                outlap = int(ev.stops.loc[(p.chaser, int(p.chaser_stop_lap))]["outlap_number"])
            except KeyError:
                outlap = int(p.chaser_stop_lap) + 1
            obs.append(ev.observed_traffic(p.chaser, outlap, p.leader))
            for o in offsets:
                proj[o].append(ev.projected_traffic(p.chaser, int(p.ref_lap), p.leader,
                                                    p.circuit_pitlane_median_sec - o))
    obs = np.array(obs, float)
    rows = []
    for o in offsets:
        pr = np.array(proj[o], float)
        ok = np.isfinite(obs) & np.isfinite(pr)
        rows.append(dict(assumed_pit_loss=f"pit-lane median - {o} s", pairs=int(ok.sum()),
                         same_count_share=float(np.mean(obs[ok] == pr[ok])),
                         correlation=float(np.corrcoef(obs[ok], pr[ok])[0, 1]),
                         mean_projected=float(pr[ok].mean()), mean_observed=float(obs[ok].mean())))
    return pd.DataFrame(rows)


def response_records(raw: Path) -> pd.DataFrame:
    """Training only: every chaser stop with a different-team rival 0-6 s ahead (D-016)."""
    laps, stops, _ = bp.load(raw)
    laps, stops = laps[laps.year.le(2023)], stops[stops.event_id.str[:4].astype(int).le(2023)]
    out = []
    for event_id, ev_laps in laps.groupby("event_id"):
        ev = bp.Event(ev_laps, stops[stops.event_id.eq(event_id)])
        recs = ev.stops[["driver_ref", "stop_lap", "outlap_number", "old_compound", "new_compound"]].to_dict("records")
        for a in recs:
            p, c = int(a["stop_lap"]), a["driver_ref"]
            r = p - 1
            if r < 1 or r not in ev.time_by_lap.index:
                continue
            tc = ev.t(c, r)
            if not np.isfinite(tc) or ev.in_pits_at(c, tc):
                continue
            ahead = ev.time_by_lap.loc[r].drop(labels=[c], errors="ignore").dropna()
            ahead = ahead[(tc - ahead > 0) & (tc - ahead <= 6.0)].sort_values(ascending=False)
            for rank, (l, tl) in enumerate(ahead.items()):
                if ev.in_pits_at(l, tl) or ev.row(c, r)["Team"] == ev.row(l, r)["Team"]:
                    continue
                l_stops = ev.stop_laps.get(l, [])
                if any(p - bp.MAX_DELAY <= s < p for s in l_stops):
                    continue                    # the rival stopped first: not a chaser-first stop
                fc, fl = ev.window(c, r, int(a["outlap_number"])), ev.window(l, r, int(a["outlap_number"]))
                clean = (bp.exclusion_reason(fc, fl, a["old_compound"] in bp.DRY and a["new_compound"] in bp.DRY)
                         == "none" and fl["dry_compound"])
                answer = [s - p for s in l_stops if p <= s <= p + bp.MAX_DELAY]
                n_c = sum(s < p for s in ev.stop_laps.get(c, []))
                n_l = sum(s < p for s in l_stops)
                out.append(dict(event_id=event_id, chaser=c, leader=l, chaser_stop_lap=p, gap_before_sec=tc - tl,
                                nearest_rival=rank == 0, clean=clean,
                                rival_ran_three_more_laps=ev.last_lap.get(l, 0) >= p + bp.MAX_DELAY,
                                cycle=("same" if n_c == n_l else "rival on a later cycle" if n_l > n_c
                                       else "rival on an earlier cycle"),
                                response=(f"d{answer[0]}" if answer else "none")))
    return pd.DataFrame(out)


def response_rate(rec: pd.DataFrame) -> pd.DataFrame:
    rec = rec[rec.clean & rec.rival_ran_three_more_laps].copy()
    rec["gap_band"] = pd.cut(rec.gap_before_sec, BANDS, labels=BAND_LABELS)
    rows = []
    for scope, d0 in (("all rivals 0-6 s ahead", rec), ("nearest rival only", rec[rec.nearest_rival])):
        for cycle in ("same", "rival on a later cycle", "rival on an earlier cycle"):
            d1 = d0[d0.cycle.eq(cycle)]
            for band, d in [("all", d1)] + [(str(b), g) for b, g in d1.groupby("gap_band", observed=True)]:
                counts = d.response.value_counts()
                n = len(d)
                later = n - counts.get("d0", 0)
                rows.append(dict(scope=scope, cycle=cycle, gap_band=band, records=n, races=d.event_id.nunique(),
                                 same_lap=int(counts.get("d0", 0)), d1=int(counts.get("d1", 0)),
                                 d2=int(counts.get("d2", 0)), d3=int(counts.get("d3", 0)),
                                 no_response=int(counts.get("none", 0)),
                                 no_response_share=counts.get("none", 0) / n if n else np.nan,
                                 no_response_share_excl_same_lap=counts.get("none", 0) / later if later else np.nan))
    return pd.DataFrame(rows)


def main(argv=None):
    cli = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    cli.add_argument("raw", type=Path)
    cli.add_argument("--pairs", type=Path, default=ROOT / "data/derived/pairs.csv")
    cli.add_argument("--out", type=Path, default=Path(__file__).resolve().parent / "output")
    a = cli.parse_args(argv)
    pairs = pd.read_csv(a.pairs, dtype={"battle_id": str, "event_id": str})
    a.out.mkdir(parents=True, exist_ok=True)
    flags = flag_table(load_laps(a.raw), pairs)
    by_split(flags, "exclusion_detail").to_csv(a.out / "exclusion_reasons_by_split.csv", index=False)
    by_split(flags[flags.in_core.eq(1)], "h3_missing_detail").to_csv(a.out / "missing_h3_by_split.csv", index=False)
    train_rates(flags).to_csv(a.out / "train_excluded_rates.csv", index=False)
    train_missing(pairs).to_csv(a.out / "train_missing_outcomes.csv", index=False)
    traffic(a.raw, pairs).to_csv(a.out / "traffic_proxy.csv", index=False)
    response_rate(response_records(a.raw)).to_csv(a.out / "no_response_rate.csv", index=False)
    (a.out / "raw_checks.json").write_text(json.dumps(dict(
        script="analysis/sensitivity/raw_checks.py", outcome_rates="train (2018-2023) only",
        held_out_use="counts of rows by split and reason", raw_files_sha256="data/raw_snapshot.sha256"), indent=2) + "\n")
    for f in ("exclusion_reasons_by_split", "missing_h3_by_split", "train_excluded_rates", "train_missing_outcomes",
              "traffic_proxy", "no_response_rate"):
        print(f"\n== {f}\n" + pd.read_csv(a.out / f"{f}.csv").round(3).to_string(index=False))


if __name__ == "__main__":
    main()
