"use strict";

const ITEMS = new Set(["espresso", "latte", "cappuccino", "flat-white", "mocha"]);

/**
 * Validate the body of POST /orders.
 * Returns { ok: true, value } or { ok: false, errors: [...] }.
 */
function validateOrder(body) {
  const errors = [];
  if (body === null || typeof body !== "object" || Array.isArray(body)) {
    return { ok: false, errors: ["body must be a JSON object"] };
  }
  if (!ITEMS.has(body.item)) {
    errors.push(`item must be one of: ${[...ITEMS].join(", ")}`);
  }
  if (!Number.isInteger(body.quantity) || body.quantity < 1 || body.quantity > 20) {
    errors.push("quantity must be an integer from 1 to 20");
  }
  if (errors.length > 0) {
    return { ok: false, errors };
  }
  return { ok: true, value: { item: body.item, quantity: body.quantity } };
}

module.exports = { validateOrder, ITEMS };
