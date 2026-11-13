#!/usr/bin/env python3
"""acceptance.py - acceptance tests for brewbase_client.py against a FRESH mock orders-api (C05-LAB12).

Usage: BREWBASE_TOKEN=lab-token-123 python acceptance.py [BASE_URL] [CLIENT_DIR]
       defaults: http://127.0.0.1:8070 and the current directory
Prints PASS/FAIL lines; exits 1 if any test fails.
"""
import os
import sys
import time

base = sys.argv[1] if len(sys.argv) > 1 else "http://127.0.0.1:8070"
sys.path.insert(0, os.path.abspath(sys.argv[2] if len(sys.argv) > 2 else "."))
failures = 0


def report(ok, text):
    global failures
    print(("PASS " if ok else "FAIL ") + text)
    failures += not ok


def expect_error(name, func, exc_name):
    try:
        func()
    except Exception as e:  # noqa: BLE001 - we want to report any wrong exception type
        report(type(e).__name__ == exc_name or exc_name in [c.__name__ for c in type(e).__mro__],
               f"{name} raises {exc_name}" + ("" if exc_name in [c.__name__ for c in type(e).__mro__]
                                               else f" (got {type(e).__name__}: {e})"))
        return e
    report(False, f"{name} raises {exc_name} (nothing was raised)")
    return None


try:
    import brewbase_client as bc
    from brewbase_client import OrdersClient
except Exception as e:  # noqa: BLE001
    print(f"FAIL cannot import OrdersClient from brewbase_client.py: {e}")
    sys.exit(1)

token = os.environ.get("BREWBASE_TOKEN", "")
c = OrdersClient(base)
report(token not in repr(c), "repr(client) does not reveal the token")
for name in ("AuthError", "NotFound", "Conflict", "InvalidRequest", "Unavailable"):
    report(hasattr(bc, name), f"module defines {name}")

try:
    report(c.healthz() is True, "healthz() returns True")
    report(c.readyz() is True, "readyz() returns True")
    orders = c.list_orders()
    report(len(orders) == 6 and orders[0]["id"] == 1001, "list_orders() returns the 6 seeded orders")
    pending = [o["id"] for o in c.list_orders(status="PENDING")]
    report(pending == [1002, 1004], f"list_orders(status='PENDING') -> [1002, 1004] (got {pending})")
    new = c.create_order("gus@example.test", [{"sku": "LATTE-M", "qty": 1}])
    report(new.get("id") == 1007 and new.get("status") == "PENDING", "create_order() returns order 1007, PENDING")
    report(c.get_order(1007)["customer"] == "gus@example.test", "get_order(1007) finds the new order")
    upd = c.update_order(1007, [{"sku": "LATTE-L", "qty": 2}])
    report(upd["items"] == [{"sku": "LATTE-L", "qty": 2}], "update_order() replaces the items")
    report(c.cancel_order(1007)["status"] == "CANCELLED", "cancel_order(1007) -> CANCELLED")
except Exception as e:  # noqa: BLE001
    report(False, f"happy path raised {type(e).__name__}: {e}")

expect_error("cancel_order(1001) on a PAID order", lambda: c.cancel_order(1001), "Conflict")
expect_error("get_order(9999)", lambda: c.get_order(9999), "NotFound")
err = expect_error("create_order with qty 0", lambda: c.create_order("x@example.test", [{"sku": "A", "qty": 0}]),
                   "InvalidRequest")
if err is not None:
    report("qty" in str(err), "the InvalidRequest message includes the server's detail about qty")
expect_error("a client with a wrong token", lambda: OrdersClient(base, token="wrong").list_orders(), "AuthError")
expect_error("a client on a port where nothing listens",
             lambda: OrdersClient("http://127.0.0.1:9", token="x").healthz(), "Unavailable")

slow_client = OrdersClient(base, timeout=(3.05, 2))
start = time.monotonic()
expect_error("slow(10) with a 2 s read timeout", lambda: slow_client.slow(10), "Unavailable")
elapsed = time.monotonic() - start
report(elapsed < 5, f"the slow request gave up after {elapsed:.1f} s instead of waiting 10 s")

saved = os.environ.pop("BREWBASE_TOKEN", None)
expect_error("OrdersClient() without BREWBASE_TOKEN", lambda: OrdersClient(base), "AuthError")
if saved is not None:
    os.environ["BREWBASE_TOKEN"] = saved

print("---")
print("All acceptance tests passed." if failures == 0 else f"{failures} acceptance test(s) failed.")
sys.exit(1 if failures else 0)
