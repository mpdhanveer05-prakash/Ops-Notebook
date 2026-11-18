"use strict";
// API integration tests against a running Brewbase stack.
// BASE_URL is orders-api, INVENTORY_URL is inventory-api.
const test = require("node:test");
const assert = require("node:assert/strict");

const BASE = process.env.BASE_URL || "http://127.0.0.1:3000";
const INVENTORY = process.env.INVENTORY_URL || "http://127.0.0.1:5000";

async function waitFor(fn, timeoutMs = 20000) {
  const end = Date.now() + timeoutMs;
  for (;;) {
    const value = await fn();
    if (value) return value;
    if (Date.now() > end) throw new Error("timed out waiting for condition");
    await new Promise((r) => setTimeout(r, 500));
  }
}

const post = (url, body) =>
  fetch(url, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify(body),
  });

async function settled(id) {
  return waitFor(async () => {
    const o = await (await fetch(`${BASE}/orders/${id}`)).json();
    return o.status !== "PENDING" ? o : null;
  });
}

test("services are ready", async () => {
  assert.equal((await fetch(`${BASE}/readyz`)).status, 200);
  assert.equal((await fetch(`${INVENTORY}/readyz`)).status, 200);
});

test("an order is confirmed by the worker and stock goes down", async () => {
  const before = await (await fetch(`${INVENTORY}/stock/latte`)).json();
  const created = await post(`${BASE}/orders`, { item: "latte", quantity: 2 });
  assert.equal(created.status, 201);
  const order = await created.json();
  assert.equal((await settled(order.id)).status, "CONFIRMED");
  const after = await (await fetch(`${INVENTORY}/stock/latte`)).json();
  assert.equal(after.quantity, before.quantity - 2);
});

test("an order for out-of-stock goods is rejected", async () => {
  // drain the mocha stock directly in the inventory service, then order one
  const stock = await (await fetch(`${INVENTORY}/stock/mocha`)).json();
  if (stock.quantity > 0) {
    await post(`${INVENTORY}/reservations`, { item: "mocha", quantity: stock.quantity });
  }
  const order = await (await post(`${BASE}/orders`, { item: "mocha", quantity: 1 })).json();
  assert.equal((await settled(order.id)).status, "REJECTED");
});
