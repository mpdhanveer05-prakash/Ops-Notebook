"""brewbase_client.py - a small client for the Brewbase orders-api (C05-LAB12 reference solution).

    from brewbase_client import OrdersClient
    client = OrdersClient("http://127.0.0.1:8070")      # token from $BREWBASE_TOKEN
    client.list_orders(status="PENDING")

Every request has a connect and a read timeout. HTTP errors become exceptions from this module,
so callers never need to look at status codes or at the requests library.
"""
import os

import requests

DEFAULT_TIMEOUT = (3.05, 10)          # (connect seconds, read seconds)


class BrewbaseError(Exception):
    """Base class: anything that went wrong talking to orders-api."""

    def __init__(self, message, status=None):
        super().__init__(message)
        self.status = status


class AuthError(BrewbaseError):        # 401, 403: fix the token, do not retry
    pass


class NotFound(BrewbaseError):         # 404
    pass


class Conflict(BrewbaseError):         # 409: the order is in the wrong state
    pass


class InvalidRequest(BrewbaseError):   # 400, 422: fix the request
    pass


class ServerError(BrewbaseError):      # 5xx: the server's problem; may be worth retrying (C05-L13)
    pass


class Unavailable(BrewbaseError):      # timeouts and connection failures
    pass


STATUS_ERRORS = {400: InvalidRequest, 401: AuthError, 403: AuthError, 404: NotFound,
                 409: Conflict, 422: InvalidRequest}


class OrdersClient:
    def __init__(self, base_url, token=None, timeout=DEFAULT_TIMEOUT):
        self.base_url = base_url.rstrip("/")
        self.timeout = timeout
        token = token or os.environ.get("BREWBASE_TOKEN")
        if not token:
            raise AuthError("no token: set BREWBASE_TOKEN or pass token=")
        self.session = requests.Session()
        self.session.headers.update({"Authorization": f"Bearer {token}",
                                     "Accept": "application/json",
                                     "User-Agent": "brewbase-client/1.0"})

    def __repr__(self):                 # never show the token
        return f"OrdersClient({self.base_url!r})"

    def _request(self, method, path, **kwargs):
        url = f"{self.base_url}{path}"
        kwargs.setdefault("timeout", self.timeout)
        try:
            resp = self.session.request(method, url, **kwargs)
        except requests.Timeout as e:
            raise Unavailable(f"{method} {path}: no answer within {kwargs['timeout']} s") from e
        except requests.ConnectionError as e:
            raise Unavailable(f"{method} {path}: cannot connect to {self.base_url}") from e
        if resp.ok:
            return resp.json() if resp.content else None
        try:
            body = resp.json()
            message = body.get("error", resp.reason)
            if body.get("details"):
                message += ": " + "; ".join(body["details"])
        except ValueError:
            message = resp.text[:200] or resp.reason
        cls = STATUS_ERRORS.get(resp.status_code, ServerError if resp.status_code >= 500 else BrewbaseError)
        raise cls(f"{method} {path} -> {resp.status_code}: {message}", status=resp.status_code)

    # health endpoints -------------------------------------------------------------------------
    def healthz(self):
        return self._request("GET", "/healthz")["status"] == "ok"

    def readyz(self):
        try:
            return self._request("GET", "/readyz")["status"] == "ready"
        except ServerError as e:
            if e.status == 503:
                return False
            raise

    # orders -----------------------------------------------------------------------------------
    def list_orders(self, status=None):
        params = {"status": status} if status else None
        return self._request("GET", "/orders", params=params)["items"]

    def get_order(self, order_id):
        return self._request("GET", f"/orders/{int(order_id)}")

    def create_order(self, customer, items):
        return self._request("POST", "/orders", json={"customer": customer, "items": items})

    def update_order(self, order_id, items):
        return self._request("PUT", f"/orders/{int(order_id)}", json={"items": items})

    def cancel_order(self, order_id):
        return self._request("DELETE", f"/orders/{int(order_id)}")

    def slow(self, seconds=10):
        return self._request("GET", "/slow", params={"seconds": seconds})
