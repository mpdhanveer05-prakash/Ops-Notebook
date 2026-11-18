"use strict";
// Integration test against a real PostgreSQL. Skipped unless DATABASE_URL is set.
const test = require("node:test");
const assert = require("node:assert/strict");

const url = process.env.DATABASE_URL;

test("PgStore round trip", { skip: !url && "DATABASE_URL not set" }, async () => {
  const { PgStore } = require("../../src/pgStore");
  const store = new PgStore(url);
  try {
    await store.init();
    const created = await store.create({ item: "latte", quantity: 2 });
    assert.equal(created.status, "PENDING");
    const updated = await store.setStatus(created.id, "CONFIRMED");
    assert.equal(updated.status, "CONFIRMED");
    assert.equal((await store.get(created.id)).item, "latte");
    assert.ok((await store.list()).some((o) => o.id === created.id));
    assert.equal(await store.get(0), null);
  } finally {
    await store.close();
  }
});
