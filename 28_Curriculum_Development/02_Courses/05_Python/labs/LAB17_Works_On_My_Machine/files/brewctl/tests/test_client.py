import pytest
import requests
import responses

from brewctl.client import ApiError, OrdersClient

BASE = "http://orders.test"


@pytest.fixture
def client():
    return OrdersClient(BASE, "t0ken", timeout=1)


@responses.activate
def test_list_orders_follows_pages(client):
    responses.get(f"{BASE}/orders", match=[responses.matchers.query_param_matcher({"page": "1"})],
                  json={"items": [{"id": 1}], "next_page": 2})
    responses.get(f"{BASE}/orders", match=[responses.matchers.query_param_matcher({"page": "2"})],
                  json={"items": [{"id": 2}], "next_page": None})
    assert [o["id"] for o in client.list_orders()] == [1, 2]
    assert responses.calls[0].request.headers["Authorization"] == "Bearer t0ken"


@responses.activate
def test_list_orders_passes_status_filter(client):
    responses.get(f"{BASE}/orders", json={"items": [], "next_page": None})
    client.list_orders(status="PENDING")
    assert "status=PENDING" in responses.calls[0].request.url


@responses.activate
def test_server_error_becomes_api_error(client):
    responses.get(f"{BASE}/orders", status=503)
    with pytest.raises(ApiError) as info:
        client.list_orders()
    assert info.value.status == 503


@responses.activate
def test_connection_failure_becomes_api_error(client):
    responses.get(f"{BASE}/orders", body=requests.ConnectionError("refused"))
    with pytest.raises(ApiError, match="cannot reach"):
        client.list_orders()


@responses.activate
@pytest.mark.parametrize(("status", "message"), [(409, "no longer"), (500, "returned 500")])
def test_cancel_errors(client, status, message):
    responses.post(f"{BASE}/orders/7/cancel", status=status)
    with pytest.raises(ApiError, match=message):
        client.cancel(7)


@responses.activate
def test_cancel_unreachable(client):
    responses.post(f"{BASE}/orders/7/cancel", body=requests.Timeout())
    with pytest.raises(ApiError, match="Timeout"):
        client.cancel(7)


@responses.activate
def test_cancel_ok(client):
    responses.post(f"{BASE}/orders/7/cancel", json={"id": 7, "status": "CANCELLED"})
    assert client.cancel(7)["status"] == "CANCELLED"
