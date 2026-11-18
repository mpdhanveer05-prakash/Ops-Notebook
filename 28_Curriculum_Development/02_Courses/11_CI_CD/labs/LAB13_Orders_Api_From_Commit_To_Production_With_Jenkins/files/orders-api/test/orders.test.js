'use strict';
const test = require('node:test');
const assert = require('node:assert');
const { totalCents } = require('../server.js');

test('totalCents adds up quantity times price', () => {
  assert.strictEqual(totalCents([{ qty: 2, priceCents: 350 }, { qty: 1, priceCents: 500 }]), 1200);
});

test('totalCents of an empty order is zero', () => {
  assert.strictEqual(totalCents([]), 0);
});
