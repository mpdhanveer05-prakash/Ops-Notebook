# brewctl

Operations CLI for Brewbase.

## Install

```bash
pipx install ./brewctl-1.0.0-py3-none-any.whl     # or: uv tool install ./brewctl-1.0.0-py3-none-any.whl
brewctl --version
```

## Develop

```bash
python3 -m venv .venv && .venv/bin/python -m pip install -e . pytest responses pytest-socket
.venv/bin/python -m pytest
```

## Release

Set `version` in `pyproject.toml`, commit, `git tag -a vX.Y.Z -m "brewctl X.Y.Z"`, then `python -m build`.
