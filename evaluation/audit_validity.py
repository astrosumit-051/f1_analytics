"""Independent training-only arithmetic audit; never refit or rescore a holdout.

Run: python evaluation/audit_validity.py <raw snapshot> --out evaluation/audit_2026_12_09.json
Only training outcomes are converted. Held-out rows are used for feature metadata
counts only. Frozen files and locked receipts are read as bytes for fingerprints.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path

import numpy as np
import pandas as pd

ROOT = Path(__file__).resolve().parents[1]


def training(path, **kwargs):
    frame = pd.read_csv(path, dtype=str, **kwargs)
    # Select before numeric conversion or any outcome calculation.
    return frame.loc[pd.to_numeric(frame.year) <= 2023].copy()


def run(raw: Path):
    pairs = training(ROOT / "data/derived/pairs.csv")
    core = pairs.loc[pairs.in_core.eq("1")].copy()
    for col in core.columns:
        if col in {"gap_before_sec", "signed_gap_comparison_sec", "tyre_age_diff", "cars_between_at_ref"} or col.startswith("success_") or col.endswith("_lap"):
            core[col] = pd.to_numeric(core[col])
    lap_cols = ["year", "round", "DriverId", "LapNumber", "Time_sec", "TrackStatus", "Rainfall", "Deleted", "FastF1Generated", "TyreLife"]
    laps = training(raw / "all_laps_enriched.csv", usecols=lap_cols)
    laps["event_id"] = laps.year + "_" + laps["round"].str.zfill(2)
    for col in ["LapNumber", "Time_sec", "TyreLife"]:
        laps[col] = pd.to_numeric(laps[col])
    stops = training(raw / "all_pit_stops.csv")
    stops = stops.loc[stops.stop_status.eq("matched")].copy()
    stops["stop_lap"] = pd.to_numeric(stops.stop_lap)
    stop_laps = stops.groupby(["event_id", "driver_ref"]).stop_lap.apply(set).to_dict()
    last = laps.groupby(["event_id", "DriverId"]).LapNumber.max().to_dict()
    idx = laps.set_index(["event_id", "DriverId", "LapNumber"])
    clocks = {(ev, int(k)): g.set_index("DriverId").Time_sec for (ev, k), g in laps.groupby(["event_id", "LapNumber"])}
    checks = {}

    def check(name, actual, expected, atol=0):
        checks.setdefault(name, {"checked": 0, "mismatches": 0})
        checks[name]["checked"] += 1
        same = bool(np.isclose(actual, expected, atol=atol, rtol=0, equal_nan=True))
        checks[name]["mismatches"] += int(not same)

    def outcome(p, start, end):
        ev, c, l = p.event_id, p.chaser, p.leader
        # A clean follow-up is required even if the chaser has already failed.
        for drv in (c, l):
            if last.get((ev, drv), 0) < end:
                return np.nan
            if any(p.comparison_lap < s <= end for s in stop_laps.get((ev, drv), set())):
                return np.nan
            for k in range(int(p.comparison_lap) + 1, int(end) + 1):
                try:
                    row = idx.loc[(ev, drv, k)]
                except KeyError:
                    return np.nan
                if row.TrackStatus != "1" or row.Rainfall != "False" or row.Deleted != "False" or row.FastF1Generated != "False" or not np.isfinite(row.Time_sec):
                    return np.nan
        for k in range(int(start), int(end) + 1):
            try:
                tc, tl = idx.loc[(ev, c, k), "Time_sec"], idx.loc[(ev, l, k), "Time_sec"]
            except KeyError:
                return np.nan
            if not (np.isfinite(tc) and np.isfinite(tl)):
                return np.nan
            if tc >= tl:
                return 0
        return 1

    for p in core.itertuples(index=False):
        ev, c, l = p.event_id, p.chaser, p.leader
        cr, lr = idx.loc[(ev, c, p.ref_lap)], idx.loc[(ev, l, p.ref_lap)]
        check("reference_clock", p.ref_lap, min(p.chaser_stop_lap, p.leader_stop_lap) - 1)
        check("comparison_clock", p.comparison_lap, max(p.chaser_stop_lap, p.leader_stop_lap) + 1)
        check("common_clock", p.common_lap, p.chaser_stop_lap + 4)
        check("reference_gap_sec", p.gap_before_sec, cr.Time_sec - lr.Time_sec, .000501)
        check("tyre_age_difference", p.tyre_age_diff, cr.TyreLife - lr.TyreLife)
        ts = clocks[(ev, int(p.ref_lap))].drop(index=[c, l])
        check("cars_between", p.cars_between_at_ref, ((ts > lr.Time_sec) & (ts < cr.Time_sec)).sum())
        check("comparison_signed_gap_sec", p.signed_gap_comparison_sec,
              idx.loc[(ev, c, p.comparison_lap), "Time_sec"] - idx.loc[(ev, l, p.comparison_lap), "Time_sec"], .000501)
        for oc, start, length in [("success_h0", p.comparison_lap, 0), ("success_h3", p.comparison_lap, 3), ("success_h5", p.comparison_lap, 5), ("success_common_h0", p.common_lap, 0), ("success_common_h3", p.common_lap, 3)]:
            check(oc, getattr(p, oc), outcome(p, start, start + length))

    complete = core.success_h3.notna()
    missing = ~complete
    known_failed = missing & core.success_h0.eq(0)
    successes = int(core.success_h3.sum())
    unidentified = int((missing & ~core.success_h0.eq(0)).sum())
    # These are sensitivity bounds under the logical sustained-success definition,
    # not replacements for the pre-specified clean-follow-up analysis.
    censoring = dict(total=len(core), complete=int(complete.sum()), missing=int(missing.sum()),
        successes=successes, missing_already_behind=int(known_failed.sum()),
        missing_not_known_failed=unidentified, complete_case_rate=successes / complete.sum(),
        known_failure_sensitivity=successes / (complete.sum() + known_failed.sum()),
        logical_lower_bound=successes / len(core), logical_upper_bound=(successes + unidentified) / len(core))

    cat = pd.read_csv(raw / "completed_race_catalog.csv", usecols=["event_id", "year", "circuitRef"])
    first_year = cat.groupby("circuitRef").year.min()
    unseen = first_year[first_year > 2023].index.tolist()
    # Read NO held-out outcomes here, only identifiers and feature metadata.
    meta = pd.read_csv(ROOT / "data/derived/pairs.csv", usecols=["event_id", "split", "circuitRef", "in_core"])
    affected = meta.loc[meta.in_core.eq(1) & meta.circuitRef.isin(unseen)]
    hashes = {}
    for folder in ["data/derived/frozen", "evaluation/locked_results", "evaluation/locked_receipts"]:
        for f in sorted((ROOT / folder).rglob("*")):
            if f.is_file():
                hashes[f.relative_to(ROOT).as_posix()] = hashlib.sha256(f.read_bytes()).hexdigest()
    return dict(training_core_pairs=len(core), arithmetic=checks, censoring=censoring,
        post_training_circuits=unseen, affected_core_feature_rows=affected.groupby(["split", "circuitRef"]).size().to_dict(),
        archived_file_sha256=hashes, heldout_outcomes_scored=False)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("raw", type=Path)
    parser.add_argument("--out", type=Path, default=ROOT / "evaluation/audit_2026_12_09.json")
    args = parser.parse_args()
    report = run(args.raw)
    report["affected_core_feature_rows"] = {"/".join(k): int(v) for k, v in report["affected_core_feature_rows"].items()}
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(json.dumps(report, indent=2, default=lambda v: v.item()) + "\n", encoding="utf-8", newline="\n")
    print(json.dumps({k: v for k, v in report.items() if k != "archived_file_sha256"}, indent=2))
    return int(any(v["mismatches"] for v in report["arithmetic"].values()))


if __name__ == "__main__":
    raise SystemExit(main())
