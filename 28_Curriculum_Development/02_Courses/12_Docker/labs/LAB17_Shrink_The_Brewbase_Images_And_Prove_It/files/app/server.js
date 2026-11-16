'use strict';
// Dependency-free stand-in for the Brewbase orders-api used to compare base images.
const http = require('node:http');

const port = Number(process.env.PORT || 3000);
const orders = [{ id: 1, item: 'flat white', status: 'CONFIRMED' }];

const server = http.createServer((req, res) => {
  if (req.url === '/healthz') {
    res.writeHead(200, { 'Content-Type': 'text/plain' });
    return res.end('ok\n');
  }
  if (req.url === '/orders') {
    res.writeHead(200, { 'Content-Type': 'application/json' });
    return res.end(JSON.stringify(orders));
  }
  res.writeHead(404);
  res.end();
});

server.listen(port, '0.0.0.0', () => console.log(`orders-api stand-in listening on ${port}`));
process.on('SIGTERM', () => server.close(() => process.exit(0)));
