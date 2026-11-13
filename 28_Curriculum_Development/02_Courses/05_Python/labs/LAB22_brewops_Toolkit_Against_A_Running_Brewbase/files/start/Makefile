# One command for everything: make check
PY ?= python

.PHONY: check lint types test wheel
check: lint types test

lint:
	$(PY) -m ruff check src tests

types:
	$(PY) -m mypy

test:
	$(PY) -m pytest -q

wheel:
	$(PY) -m pip wheel --no-deps --no-build-isolation -w dist .
