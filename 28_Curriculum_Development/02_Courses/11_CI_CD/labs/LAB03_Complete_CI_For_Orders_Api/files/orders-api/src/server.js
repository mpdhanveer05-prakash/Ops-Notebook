"use strict";

const { createApp } = require("./app");
const { MemoryStore } = require("./store");

async function main() {
  let store;
  if (process.env.DATABASE_URL) {
    const { PgStore } = require("./pgStore");
    store = new PgStore(process.env.DATABASE_URL);
    await store.init();
  } else {
    store = new MemoryStore();
  }
  const port = Number(process.env.PORT || 3000);
  const server = createApp({ store });
  server.listen(port, () => {
    console.log(JSON.stringify({ level: "info", message: "orders-api listening", port }));
  });
  const stop = () => server.close(() => store.close().then(() => process.exit(0)));
  process.on("SIGTERM", stop);
  process.on("SIGINT", stop);
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
