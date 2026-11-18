"use strict";

const http = require("node:http");
const { validateOrder } = require("./validate");
const { versionInfo } = require("./version");

const VALID_STATUS = new Set(["PENDING", "CONFIRMED", "REJECTED"]);

function send(res, status, body) {
  const payload = JSON.stringify(body);
  res.writeHead(status, {
    "content-type": "application/json",
    "content-length": Buffer.byteLength(payload),
  });
  res.end(payload);
}

function readJson(req) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    req.on("data", (c) => chunks.push(c));
    req.on("end", () => {
      try {
        resolve(chunks.length ? JSON.parse(Buffer.concat(chunks).toString("utf8")) : null);
      } catch (err) {
        reject(err);
      }
    });
    req.on("error", reject);
  });
}

/** Build the HTTP server. `store` has create/get/list/setStatus/close. */
function createApp({ store, env = process.env }) {
  return http.createServer(async (req, res) => {
    const url = new URL(req.url, "http://localhost");
    const parts = url.pathname.split("/").filter(Boolean);
    try {
      if (req.method === "GET" && url.pathname === "/healthz") {
        return send(res, 200, { status: "ok" });
      }
      if (req.method === "GET" && url.pathname === "/readyz") {
        // Brewbase failure switch: DROP_READINESS makes the service report "not ready".
        if (env.DROP_READINESS === "true") return send(res, 503, { status: "not ready" });
        return send(res, 200, { status: "ready" });
      }
      if (req.method === "GET" && url.pathname === "/version") {
        return send(res, 200, versionInfo(env));
      }
      if (parts[0] === "orders" && parts.length === 1) {
        if (req.method === "GET") return send(res, 200, await store.list());
        if (req.method === "POST") {
          let body;
          try {
            body = await readJson(req);
          } catch {
            return send(res, 400, { errors: ["invalid JSON"] });
          }
          const result = validateOrder(body);
          if (!result.ok) return send(res, 400, { errors: result.errors });
          return send(res, 201, await store.create(result.value));
        }
      }
      if (parts[0] === "orders" && parts.length === 2) {
        const id = Number(parts[1]);
        if (!Number.isInteger(id)) return send(res, 400, { errors: ["id must be an integer"] });
        if (req.method === "GET") {
          const order = await store.get(id);
          return order ? send(res, 200, order) : send(res, 404, { errors: ["not found"] });
        }
        if (req.method === "PATCH") {
          let body;
          try {
            body = await readJson(req);
          } catch {
            return send(res, 400, { errors: ["invalid JSON"] });
          }
          if (!body || !VALID_STATUS.has(body.status)) {
            return send(res, 400, { errors: ["status must be PENDING, CONFIRMED or REJECTED"] });
          }
          const order = await store.setStatus(id, body.status);
          return order ? send(res, 200, order) : send(res, 404, { errors: ["not found"] });
        }
      }
      return send(res, 404, { errors: ["no such route"] });
    } catch (err) {
      console.error(JSON.stringify({ level: "error", message: err.message }));
      return send(res, 500, { errors: ["internal error"] });
    }
  });
}

module.exports = { createApp };
