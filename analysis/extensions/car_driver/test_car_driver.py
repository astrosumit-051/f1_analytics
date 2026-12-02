"""python -m pytest analysis/extensions/car_driver -q"""
import sys
from pathlib import Path

import numpy as np
import pandas as pd

sys.path.insert(0, str(Path(__file__).resolve().parent))
from strength import rolling_prior  # noqa: E402
from analyze import pair_features  # noqa: E402


def test_rolling_prior_uses_only_earlier_races():
    d = pd.DataFrame({"team": ["a"] * 4, "k": [0, 1, 2, 3], "year": [2021, 2021, 2022, 2022],
                      "v": [1.0, 3.0, np.nan, 10.0]})
    out = rolling_prior(d, "team", "v", 5, "mean")
    assert np.isnan(out[0])                      # nothing before the first race
    assert out[1] == 1.0 and out[2] == 2.0       # the race's own value is never used
    assert out[3] == 2.0                         # a missing race is skipped
    era = rolling_prior(d, "team", "v", 5, "mean", same_era=True)
    assert np.isnan(era[2]) and np.isnan(era[3])  # 2022 restarts and its first value is missing


def test_rolling_prior_window_and_minimum():
    d = pd.DataFrame({"team": ["a"] * 7, "k": range(7), "year": [2019] * 7, "v": [1.0, 2, 3, 4, 5, 6, 7]})
    assert rolling_prior(d, "team", "v", 5, "mean")[6] == np.mean([2, 3, 4, 5, 6])
    med = rolling_prior(d, "team", "v", 10, "median", min_n=3)
    assert np.isnan(med[2]) and med[3] == 2.0


def test_pair_features_are_chaser_minus_leader():
    team = pd.DataFrame({"event_id": ["2020_01"] * 2, "team": ["x", "y"], "car_pace5_era": [0.2, 1.0],
                         "car_pace5": [0.2, 1.0], "car_grid5_era": [3.0, 9.0], "car_grid5": [3.0, 9.0],
                         "champ_rank": [1.0, 5.0]})
    driver = pd.DataFrame({"event_id": ["2020_01"] * 2, "DriverId": ["c", "l"], "team": ["x", "y"],
                           "drv_tm_pace10": [-0.1, 0.3], "drv_tm_grid10": [-1.0, 2.0]})
    train = pd.DataFrame({"battle_id": ["b"], "event_id": ["2020_01"], "year": [2020], "chaser": ["c"], "leader": ["l"]})
    f = pair_features(train, team, driver).iloc[0]
    assert np.isclose(f.d_car_pace5_era, -0.8) and f.d_champ_rank == -4.0 and np.isclose(f.d_drv_tm_pace10, -0.4)
