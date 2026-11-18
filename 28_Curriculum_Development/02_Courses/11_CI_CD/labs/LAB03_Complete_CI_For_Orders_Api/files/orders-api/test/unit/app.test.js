"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");
const { createApp } = require("../../src/app");
const { MemoryStore } = require("../../src/store");

async function withServer(env, fn) {
  const server = createApp({ store: new MemoryStore(), env });
  await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
  const base = `http://127.0.0.1:${server.address().port}`;
  try {
    await fn(base);
  } finally {
    await new Promise((resolve) => server.close(resolve));
  }
}

const json = (body) => ({
  headers: { "content-type": "application/json" },
  body: JSON.stringify(body),
});

test("healthz and readyz", async () => {
  await withServer({}, async (base) => {
    assert.equal((await fetch(`${base}/healthz`)).status, 200);
    assert.equal((await fetch(`${base}/readyz`)).status, 200);
  });
});

test("DROP_READINESS turns readiness off", async () => {
  await withServer({ DROP_READINESS: "true" }, async (base) => {
    assert.equal((await fetch(`${base}/readyz`)).status, 503);
    assert.equal((await fetch(`${base}/healthz`)).status, 200);
  });
});

test("version comes from the environment", async () => {
  await withServer({ APP_VERSION: "1.2.3", GIT_SHA: "abc1234" }, async (base) => {
    const body = await (await fetch(`${base}/version`)).json();
    assert.deepEqual(body, { version: "1.2.3", commit: "abc1234" });
  });
});

test("create, read and confirm an order", async () => {
  await withServer({}, async (base) => {
    const created = await fetch(`${base}/orders`, {
      method: "POST",
      ...json({ item: "espresso", quantity: 3 }),
    });
    assert.equal(created.status, 201);
    const order = await created.json();
    assert.equal(order.status, "PENDING");

    const got = await (await fetch(`${base}/orders/${order.id}`)).json();
    assert.equal(got.item, "espresso");

    const patched = await fetch(`${base}/orders/${order.id}`, {
      method: "PATCH",
      ...json({ status: "CONFIRMED" }),
    });
    assert.equal((await patched.json()).status, "CONFIRMED");
    assert.equal((await (await fetch(`${base}/orders`)).json()).length, 1);
  });
});

test("bad input and unknown routes", async () => {
  await withServer({}, async (base) => {
    const bad = await fetch(`${base}/orders`, { method: "POST", ...json({ item: "x" }) });
    assert.equal(bad.status, 400);
    const broken = await fetch(`${base}/orders`, { method: "POST", body: "{nope" });
    assert.equal(broken.status, 400);
    assert.equal((await fetch(`${base}/orders/999`)).status, 404);
    assert.equal((await fetch(`${base}/orders/abc`)).status, 400);
    assert.equal((await fetch(`${base}/nothing`)).status, 404);
    const badStatus = await fetch(`${base}/orders/1`, {
      method: "PATCH",
      ...json({ status: "X" }),
    });
    assert.equal(badStatus.status, 400);
  });
});
