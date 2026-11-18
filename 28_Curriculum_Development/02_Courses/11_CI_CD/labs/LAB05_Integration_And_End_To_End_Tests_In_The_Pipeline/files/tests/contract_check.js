"use strict";
// Provider-side check of the consumer contract in contracts/web-orders.json.
// A tiny home-made consumer-driven contract: the CONSUMER (web) writes what it needs from
// orders-api; the PROVIDER pipeline verifies that the real service still delivers it.
const fs = require("node:fs");
const path = require("node:path");

const BASE = process.env.BASE_URL || "http://127.0.0.1:3000";
const file = path.join(__dirname, "..", "contracts", "web-orders.json");
const contract = JSON.parse(fs.readFileSync(file, "utf8"));

function typeProblems(obj, spec) {
  return Object.entries(spec)
    .filter(([field, type]) => typeof obj[field] !== type)
    .map(([field, type]) => `${field}: expected ${type}, got ${typeof obj[field]}`);
}

async function main() {
  let failures = 0;
  for (const it of contract.interactions) {
    const opts = { method: it.request.method };
    if (it.request.body) {
      opts.headers = { "content-type": "application/json" };
      opts.body = JSON.stringify(it.request.body);
    }
    const res = await fetch(`${BASE}${it.request.path}`, opts);
    const body = await res.json();
    let problems = [];
    if (res.status !== it.response.status) {
      problems.push(`status ${res.status}, expected ${it.response.status}`);
    }
    if (it.response.fields) problems = problems.concat(typeProblems(body, it.response.fields));
    if (it.response.array_of) {
      if (!Array.isArray(body) || body.length === 0) problems.push("expected a non-empty array");
      else problems = problems.concat(typeProblems(body[0], it.response.array_of));
    }
    const label = `contract ${contract.consumer}->${contract.provider}: ${it.name}`;
    console.log(`${problems.length ? "FAIL" : "PASS"} ${label} ${problems.join("; ")}`.trim());
    if (problems.length) failures += 1;
  }
  process.exit(failures ? 1 : 0);
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
