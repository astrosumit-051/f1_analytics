"""Extension 8 (issue #66): car and driver strength measures, one row per team or
driver per race, each built only from races before that race.

    python analysis/extensions/car_driver/strength.py <path to F1_Pit_Wall_2018_2026>

Reads `sessions/<event>/results.csv` (grid, points, team) and `all_laps_enriched.csv`
(lap times) for the training seasons 2018-2023 only. No undercut outcome is read here.
Writes `output/team_race.csv` and `output/driver_race.csv`.

Per race (inputs to the rolling measures):
- clean lap: green (TrackStatus "1"), IsAccurate, not deleted, not an in- or out-lap,
  dry compound, and no slower than 107% of that driver's median clean lap in the race;
- driver pace: median clean lap, as % slower than the race's fastest driver median.
  Needs at least 10 clean laps, otherwise missing;
- team pace: the better of its drivers' pace; team grid: mean grid slot of its cars
  (a pit-lane start or a missing grid slot counts as 20);
- teammate gaps: driver minus the mean of the other cars of the team, for grid and pace.

Rolling measures (strictly earlier races of the 2018-2023 sequence):
- car_pace5, car_grid5: mean of the team's last 5 non-missing values, carried across
  seasons; *_era: only earlier races of the same rule era (before 2022 / 2022 on);
- champ_rank: constructor rank on race points scored earlier in the season (ties
  share the average rank); in a season's first race, last season's final rank;
  missing in the first race of 2018;
- drv_tm_grid10, drv_tm_pace10: median of the driver's last 10 non-missing teammate
  gaps (any team, carried across seasons), at least 3, otherwise missing.

Team names follow the entry, so renamed teams keep one history: Force India and
Racing Point are Aston Martin, Sauber is Alfa, Toro Rosso is AlphaTauri, Renault is
Alpine. Grid position stands in for qualifying because the snapshot has no
qualifying times; it includes grid penalties.
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
import pandas as pd

HERE = Path(__file__).resolve().parent
LINEAGE = {"force_india": "aston_martin", "racing_point": "aston_martin", "sauber": "alfa",
           "toro_rosso": "alphatauri", "renault": "alpine"}
LAST_SEASON = 2023
DRY = ("SOFT", "MEDIUM", "HARD", "SUPERSOFT", "ULTRASOFT", "HYPERSOFT", "SUPERHARD")   # as pipeline/build_pairs.py


def load_results(raw: Path) -> pd.DataFrame:
    frames = []
    for f in sorted((raw / "sessions").glob("*/results.csv")):
        event = f.parent.name
        if int(event[:4]) > LAST_SEASON:
            continue
        r = pd.read_csv(f, usecols=["DriverId", "TeamId", "GridPosition", "Points"])
        frames.append(r.assign(event_id=event))
    res = pd.concat(frames, ignore_index=True)
    res["year"] = res.event_id.str[:4].astype(int)
    res["team"] = res.TeamId.replace(LINEAGE)
    grid = pd.to_numeric(res.GridPosition, errors="coerce")
    res["grid"] = grid.where(grid > 0, 20.0).fillna(20.0)
    res["points"] = pd.to_numeric(res.Points, errors="coerce").fillna(0.0)
    return res[["event_id", "year", "DriverId", "team", "grid", "points"]]


def driver_pace(raw: Path) -> pd.DataFrame:
    cols = ["year", "round", "DriverId", "LapTime_sec", "TrackStatus", "IsAccurate",
            "PitInTime_sec", "PitOutTime_sec", "Deleted", "Compound"]
    laps = pd.read_csv(raw / "all_laps_enriched.csv", usecols=cols, dtype={"TrackStatus": str}, low_memory=False)
    laps = laps[laps.year <= LAST_SEASON]
    laps["event_id"] = laps.year.astype(str) + "_" + laps["round"].astype(int).astype(str).str.zfill(2)
    ok = (laps.TrackStatus.eq("1") & laps.IsAccurate.astype(str).eq("True") & ~laps.Deleted.astype(str).eq("True")
          & laps.PitInTime_sec.isna() & laps.PitOutTime_sec.isna() & laps.LapTime_sec.notna()
          & laps.Compound.isin(DRY))
    g = laps.loc[ok, ["event_id", "DriverId", "LapTime_sec"]]
    g = g[g.LapTime_sec <= 1.07 * g.groupby(["event_id", "DriverId"]).LapTime_sec.transform("median")]
    pace = g.groupby(["event_id", "DriverId"]).LapTime_sec.agg(median_lap="median", clean_laps="size").reset_index()
    pace = pace[pace.clean_laps >= 10].copy()
    pace["pace_pct"] = 100 * (pace.median_lap / pace.groupby("event_id").median_lap.transform("min") - 1)
    return pace


def rolling_prior(values: pd.DataFrame, key: str, col: str, n: int, stat: str, min_n: int = 1,
                  same_era: bool = False) -> pd.Series:
    """For each row, `stat` of the last n non-missing `col` values of the same `key`
    in strictly earlier races (rows sorted by race order k)."""
    out = pd.Series(np.nan, index=values.index)
    for _, d in values.sort_values("k").groupby(key):
        hist_v, hist_era = [], []
        for i, row in d.iterrows():
            era = row.year >= 2022
            v = [x for x, e in zip(hist_v, hist_era) if not np.isnan(x) and (not same_era or e == era)][-n:]
            if len(v) >= min_n:
                out[i] = np.mean(v) if stat == "mean" else np.median(v)
            hist_v.append(float(row[col])); hist_era.append(era)
    return out


def build(raw: Path) -> tuple[pd.DataFrame, pd.DataFrame]:
    res = load_results(raw)
    pace = driver_pace(raw)
    events = sorted(res.event_id.unique())
    res["k"] = res.event_id.map({e: i for i, e in enumerate(events)})
    res = res.merge(pace[["event_id", "DriverId", "clean_laps", "pace_pct"]], on=["event_id", "DriverId"], how="left")

    team = (res.groupby(["event_id", "k", "year", "team"], as_index=False)
               .agg(team_grid=("grid", "mean"), team_pace=("pace_pct", "min"), team_points=("points", "sum")))
    team["car_grid5"] = rolling_prior(team, "team", "team_grid", 5, "mean")
    team["car_grid5_era"] = rolling_prior(team, "team", "team_grid", 5, "mean", same_era=True)
    team["car_pace5"] = rolling_prior(team, "team", "team_pace", 5, "mean")
    team["car_pace5_era"] = rolling_prior(team, "team", "team_pace", 5, "mean", same_era=True)
    team = team.sort_values(["team", "k"])
    team["points_before"] = team.groupby(["team", "year"]).team_points.cumsum() - team.team_points
    team["champ_rank"] = team.groupby("event_id").points_before.rank(ascending=False, method="average")
    final = team.groupby(["year", "team"], as_index=False).team_points.sum()
    final["prev_final_rank"] = final.groupby("year").team_points.rank(ascending=False, method="average")
    final["year"] += 1
    team = team.merge(final[["year", "team", "prev_final_rank"]], on=["year", "team"], how="left")
    first = team.k.eq(team.groupby("year").k.transform("min"))
    team.loc[first, "champ_rank"] = team.loc[first, "prev_final_rank"]       # NaN in 2018 round 1 and for new teams
    team = team.drop(columns="prev_final_rank").sort_values(["k", "team"]).reset_index(drop=True)

    by = res.groupby(["event_id", "team"])
    n_cars = by.grid.transform("count")
    res["tm_grid_gap"] = np.where(n_cars > 1, res.grid - (by.grid.transform("sum") - res.grid) / (n_cars - 1), np.nan)
    n_pace = by.pace_pct.transform("count")
    other = (by.pace_pct.transform("sum") - res.pace_pct) / (n_pace - 1)
    res["tm_pace_gap"] = np.where(res.pace_pct.notna() & (n_pace > 1), res.pace_pct - other, np.nan)
    res["drv_tm_grid10"] = rolling_prior(res, "DriverId", "tm_grid_gap", 10, "median", min_n=3)
    res["drv_tm_pace10"] = rolling_prior(res, "DriverId", "tm_pace_gap", 10, "median", min_n=3)
    driver = res.sort_values(["k", "DriverId"]).reset_index(drop=True)
    return team, driver


def main(argv=None):
    argv = sys.argv[1:] if argv is None else argv
    if len(argv) != 1:
        sys.exit("usage: strength.py <path to F1_Pit_Wall_2018_2026>")
    team, driver = build(Path(argv[0]))
    out = HERE / "output"
    out.mkdir(exist_ok=True)
    team.to_csv(out / "team_race.csv", index=False, float_format="%.6f")
    driver[["event_id", "k", "year", "DriverId", "team", "grid", "points", "clean_laps", "pace_pct", "tm_grid_gap",
            "tm_pace_gap", "drv_tm_grid10", "drv_tm_pace10"]].to_csv(out / "driver_race.csv", index=False, float_format="%.6f")
    print(f"team_race.csv: {len(team)} rows, {team.event_id.nunique()} races; driver_race.csv: {len(driver)} rows")


if __name__ == "__main__":
    main()
