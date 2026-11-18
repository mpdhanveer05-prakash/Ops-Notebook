"use strict";

const { Pool } = require("pg");

/** PostgreSQL order store, used when DATABASE_URL is set. */
class PgStore {
  constructor(connectionString) {
    this.pool = new Pool({ connectionString });
  }

  async init() {
    await this.pool.query(`
      CREATE TABLE IF NOT EXISTS orders (
        id SERIAL PRIMARY KEY,
        item TEXT NOT NULL,
        quantity INTEGER NOT NULL,
        status TEXT NOT NULL DEFAULT 'PENDING'
      )`);
  }

  async create({ item, quantity }) {
    const r = await this.pool.query(
      "INSERT INTO orders (item, quantity) VALUES ($1, $2) RETURNING id, item, quantity, status",
      [item, quantity],
    );
    return r.rows[0];
  }

  async get(id) {
    const r = await this.pool.query("SELECT id, item, quantity, status FROM orders WHERE id = $1", [
      id,
    ]);
    return r.rows[0] || null;
  }

  async list() {
    const r = await this.pool.query("SELECT id, item, quantity, status FROM orders ORDER BY id");
    return r.rows;
  }

  async setStatus(id, status) {
    const r = await this.pool.query(
      "UPDATE orders SET status = $2 WHERE id = $1 RETURNING id, item, quantity, status",
      [id, status],
    );
    return r.rows[0] || null;
  }

  async close() {
    await this.pool.end();
  }
}

module.exports = { PgStore };
