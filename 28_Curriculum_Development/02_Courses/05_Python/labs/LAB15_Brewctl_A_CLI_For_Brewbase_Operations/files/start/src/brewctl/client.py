"""A small client for the Brewbase orders API."""

import requests


class ApiError(Exception):
    """The API answered with an error status or could not be reached."""

    def __init__(self, message: str, status: int | None = None):
        super().__init__(message)
        self.status = status


class OrdersClient:
    def __init__(self, base_url: str, token: str, timeout: float = 5.0):
        self.base_url = base_url.rstrip("/")
        self.timeout = timeout
        self.session = requests.Session()
        self.session.headers["Authorization"] = f"Bearer {token}"

    def _get(self, path: str, params: dict | None = None) -> dict:
        try:
            r = self.session.get(self.base_url + path, params=params, timeout=self.timeout)
        except requests.RequestException as exc:
            raise ApiError(f"cannot reach {self.base_url}: {exc.__class__.__name__}") from exc
        if r.status_code >= 400:
            raise ApiError(f"GET {path} returned {r.status_code}", r.status_code)
        return r.json()

    def list_orders(self, status: str | None = None) -> list[dict]:
        """Return every order, following the API's page/next_page pagination."""
        orders: list[dict] = []
        page: int | None = 1
        while page is not None:
            params = {"page": page}
            if status:
                params["status"] = status
            body = self._get("/orders", params)
            orders.extend(body["items"])
            page = body.get("next_page")
        return orders

    def cancel(self, order_id: int) -> dict:
        try:
            r = self.session.post(f"{self.base_url}/orders/{order_id}/cancel", timeout=self.timeout)
        except requests.RequestException as exc:
            raise ApiError(f"cannot reach {self.base_url}: {exc.__class__.__name__}") from exc
        if r.status_code == 409:
            raise ApiError(f"order {order_id} can no longer be cancelled", 409)
        if r.status_code >= 400:
            raise ApiError(f"cancel {order_id} returned {r.status_code}", r.status_code)
        return r.json()

    def probe(self, path: str) -> int:
        """GET a path such as /healthz and return the HTTP status code (no exception for 4xx/5xx)."""
        try:
            return self.session.get(self.base_url + path, timeout=self.timeout).status_code
        except requests.RequestException as exc:
            raise ApiError(f"cannot reach {self.base_url}: {exc.__class__.__name__}") from exc
