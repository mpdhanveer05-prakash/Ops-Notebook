"""brewbase_client.py - a small client for the Brewbase orders-api (C05-LAB12).

Contract (acceptance.py tests exactly this):
  OrdersClient(base_url, token=None, timeout=(3.05, 10))   token falls back to $BREWBASE_TOKEN
  .healthz() -> bool   .readyz() -> bool
  .list_orders(status=None) -> list   .get_order(id) -> dict   .create_order(customer, items) -> dict
  .update_order(id, items) -> dict    .cancel_order(id) -> dict   .slow(seconds=10)
Exceptions defined in this module: AuthError, NotFound, Conflict, InvalidRequest, Unavailable
"""
import os

import requests

DEFAULT_TIMEOUT = (3.05, 10)


class OrdersClient:
    def __init__(self, base_url, token=None, timeout=DEFAULT_TIMEOUT):
        self.base_url = base_url.rstrip("/")
        # TODO: token, a requests.Session with the Authorization header, timeouts

    # TODO: _request() plus one method per endpoint
