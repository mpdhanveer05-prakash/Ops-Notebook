'use strict';
// Stand-in for the Brewbase orders-api used in C12-LAB07 (no dependencies on purpose).
// Routes: GET /healthz, GET /whoami, GET /orders, POST /orders
const http = require('node:http');

const port = Number(process.env.PORT || 3000);
const shop = process.env.SHOP_NAME || 'unnamed-shop';
const orders = [];

const server = http.createServer((req, res) => {
  const send = (code, body) => {
    res.writeHead(code, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify(body));
  };
  if (req.method === 'GET' && req.url === '/healthz') return send(200, { status: 'ok' });
  if (req.method === 'GET' && req.url === '/whoami') {
    return send(200, { uid: process.getuid ? process.getuid() : -1, gid: process.getgid ? process.getgid() : -1, shop, node: process.version });
  }
  if (req.method === 'GET' && req.url === '/orders') return send(200, orders);
  if (req.method === 'POST' && req.url === '/orders') {
    const order = { id: orders.length + 1, status: 'PENDING' };
    orders.push(order);
    return send(201, order);
  }
  return send(404, { error: 'not found' });
});

server.listen(port, '0.0.0.0', () => {
  console.log(JSON.stringify({ level: 'info', msg: 'orders-api listening', port, shop }));
});

// Graceful shutdown: stop accepting connections, finish in-flight requests, exit 0.
function shutdown(signal) {
  console.log(JSON.stringify({ level: 'info', msg: 'shutting down', signal }));
  server.close(() => process.exit(0));
  setTimeout(() => process.exit(1), 1500).unref();
}
process.on('SIGTERM', () => shutdown('SIGTERM'));
process.on('SIGINT', () => shutdown('SIGINT'));
