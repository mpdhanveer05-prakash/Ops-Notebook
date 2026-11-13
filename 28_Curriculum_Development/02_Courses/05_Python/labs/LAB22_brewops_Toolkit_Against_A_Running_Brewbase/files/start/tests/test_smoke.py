"""Starter smoke test. Add your own tests next to it: one file per module (test_checks.py, test_stuck.py, ...)."""

from pathlib import Path

from brewops.config import load_config


def test_config_env_overrides_file(tmp_path: Path) -> None:
    f = tmp_path / "c.toml"
    f.write_text('api_url = "http://file.test"\n', encoding="utf-8")
    assert load_config(f, {}).api_url == "http://file.test"
    assert load_config(f, {"BREWOPS_API_URL": "http://env.test"}).api_url == "http://env.test"
