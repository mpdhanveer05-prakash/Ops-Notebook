'use strict';
// Tiny HTTP server for C12-LAB04. Set HANDLE_SIGTERM=0 to run without a SIGTERM handler.
const http = require('http');

const handle = process.env.HANDLE_SIGTERM !== '0';
const port = Number(process.env.PORT || 3000);

const server = http.createServer((req, res) => {
  res.writeHead(200, { 'content-type': 'application/json' });
  res.end(JSON.stringify({ status: 'ok', pid: process.pid }));
});

server.listen(port, () => {
  console.log(JSON.stringify({ msg: 'listening', port, pid: process.pid, handleSigterm: handle }));
});

if (handle) {
  process.on('SIGTERM', () => {
    console.log(JSON.stringify({ msg: 'SIGTERM received, closing' }));
    server.close(() => process.exit(0));
    setTimeout(() => process.exit(1), 5000).unref();
  });
}
