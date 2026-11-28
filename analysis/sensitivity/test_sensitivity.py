"""Guards for the training-only sensitivity scripts: python -m pytest analysis/sensitivity -q"""
import sys
from pathlib import Path

import numpy as np
import pandas as pd
import pytest

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE.parents[1] / "report" / "figures"))
import window_checks as wc  # noqa: E402
import make_report_figures as mrf  # noqa: E402


def frame(**cols):
    base = dict(in_core=[1, 1, 1], split=["train", "tune", "test"], year=[2019, 2024, 2025],
                battle_id=["a", "b", "c"], success_h3=[1.0, 0.0, 1.0], success_h0=[1.0, 0.0, 1.0],
                signed_gap_comparison_sec=[-0.1, 0.2, -0.3], horizon3_status=["ok"] * 3, tyre_age_diff=[0, 3, -33])
    base.update(cols)
    return pd.DataFrame(base)


def test_training_core_keeps_only_training_rows():
    assert wc.training_core(frame()).battle_id.tolist() == ["a"]


def test_training_core_refuses_a_mislabelled_season():
    with pytest.raises(ValueError):
        wc.training_core(frame(year=[2024, 2024, 2025]))


def test_outcome_free_drops_every_outcome_column():
    held = wc.outcome_free(frame())
    assert set(held.split) == {"tune", "test"}
    assert not [c for c in held.columns if c.startswith("success_")]
    assert "signed_gap_comparison_sec" not in held and "horizon3_status" not in held
    assert held.tyre_age_diff.tolist() == [3, -33]


def test_wilson_interval_matches_known_values():
    lo, hi = mrf.wilson(np.array([19, 7]), np.array([114, 44]))
    assert np.allclose(lo, [0.109, 0.079], atol=1e-3)
    assert np.allclose(hi, [0.246, 0.294], atol=1e-3)
