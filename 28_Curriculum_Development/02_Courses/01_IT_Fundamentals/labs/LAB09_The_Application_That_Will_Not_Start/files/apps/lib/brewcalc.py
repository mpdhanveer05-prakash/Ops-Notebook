"""brewcalc: a tiny stock-calculation library used by stock-report (C01-LAB09, written for this course)."""


def below_reorder_level(stock):
    """Return the names of items whose quantity is below their reorder level."""
    return [name for name, (have, reorder_at) in stock.items() if have < reorder_at]
