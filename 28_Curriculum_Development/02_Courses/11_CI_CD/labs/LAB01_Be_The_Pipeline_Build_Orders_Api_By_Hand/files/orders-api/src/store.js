"use strict";

/** In-memory order store. Same async interface as the PostgreSQL store. */
class MemoryStore {
  constructor() {
    this.orders = new Map();
    this.nextId = 1;
  }

  async create({ item, quantity }) {
    const order = { id: this.nextId++, item, quantity, status: "PENDING" };
    this.orders.set(order.id, order);
    return order;
  }

  async get(id) {
    return this.orders.get(id) || null;
  }

  async list() {
    return [...this.orders.values()];
  }

  async setStatus(id, status) {
    const order = this.orders.get(id);
    if (!order) return null;
    order.status = status;
    return order;
  }

  async close() {}
}

module.exports = { MemoryStore };
