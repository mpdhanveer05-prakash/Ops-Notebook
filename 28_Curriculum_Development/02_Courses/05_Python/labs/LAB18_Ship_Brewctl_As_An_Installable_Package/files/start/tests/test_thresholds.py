import pytest

from brewctl.thresholds import classify


@pytest.mark.parametrize(
    ("value", "expected"),
    [
        (0.0, "OK"),
        (0.99, "OK"),
        (1.0, "WARN"),  # boundary: warn is inclusive
        (4.99, "WARN"),
        (5.0, "CRIT"),  # boundary: crit is inclusive
        (100.0, "CRIT"),
    ],
)
def test_classify_table(value, expected):
    assert classify(value, warn=1.0, crit=5.0) == expected


def test_warn_above_crit_is_rejected():
    with pytest.raises(ValueError, match="must not be greater"):
        classify(3.0, warn=10.0, crit=5.0)
