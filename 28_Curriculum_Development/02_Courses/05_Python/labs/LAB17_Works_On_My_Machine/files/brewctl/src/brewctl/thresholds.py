"""Turn a measured value into OK, WARN or CRIT."""


def classify(value: float, warn: float, crit: float) -> str:
    """Return "CRIT" at or above crit, "WARN" at or above warn, else "OK".

    The boundaries are inclusive: a disk at exactly 90 percent with crit=90 is CRIT.
    """
    if warn > crit:
        raise ValueError(f"warn ({warn}) must not be greater than crit ({crit})")
    if value >= crit:
        return "CRIT"
    if value >= warn:
        return "WARN"
    return "OK"
