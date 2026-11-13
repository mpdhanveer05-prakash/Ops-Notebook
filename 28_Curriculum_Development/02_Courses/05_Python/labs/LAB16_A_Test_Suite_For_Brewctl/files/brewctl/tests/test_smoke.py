"""A starting test so `pytest` has something to run. Add your own test files next to it."""

from brewctl import __version__


def test_version_is_set():
    assert __version__
