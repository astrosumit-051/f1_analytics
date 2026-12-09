"""Sentinels for the independent audit's outcome access boundary."""
import importlib.util
from pathlib import Path

spec = importlib.util.spec_from_file_location("audit_validity", Path(__file__).with_name("audit_validity.py"))
audit = importlib.util.module_from_spec(spec)
spec.loader.exec_module(audit)


def test_training_filter_drops_protected_values_before_outcome_conversion(tmp_path):
    path = tmp_path / "pairs.csv"
    path.write_text("year,split,success_h3\n2018,train,1\n2025,test,DO_NOT_CONVERT\n2026,transfer,DO_NOT_CONVERT\n")
    rows = audit.training(path)
    assert rows.success_h3.tolist() == ["1"]


def test_training_filter_works_on_raw_files_without_a_split(tmp_path):
    path = tmp_path / "raw.csv"
    path.write_text("year,value\n2023,known\n2024,protected\n2025,protected\n")
    assert audit.training(path).value.tolist() == ["known"]
