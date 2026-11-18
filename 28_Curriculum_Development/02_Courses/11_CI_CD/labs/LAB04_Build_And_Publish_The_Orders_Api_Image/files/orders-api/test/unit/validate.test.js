"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");
const { validateOrder } = require("../../src/validate");

test("accepts a valid order", () => {
  const r = validateOrder({ item: "latte", quantity: 2 });
  assert.equal(r.ok, true);
  assert.deepEqual(r.value, { item: "latte", quantity: 2 });
});

test("rejects an unknown item", () => {
  const r = validateOrder({ item: "soup", quantity: 1 });
  assert.equal(r.ok, false);
  assert.match(r.errors[0], /item must be one of/);
});

test("rejects quantity out of range", () => {
  for (const q of [0, 21, 1.5, "2", undefined]) {
    assert.equal(validateOrder({ item: "mocha", quantity: q }).ok, false, `quantity ${q}`);
  }
});

test("rejects non-object bodies", () => {
  for (const b of [null, [], "x", 3]) {
    assert.equal(validateOrder(b).ok, false);
  }
});
