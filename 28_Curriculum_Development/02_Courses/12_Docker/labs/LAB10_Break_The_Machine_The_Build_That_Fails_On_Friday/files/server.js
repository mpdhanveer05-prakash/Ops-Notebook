'use strict';
// Stand-in orders service for C12-LAB10. It reads two config files at start-up and writes a marker
// file into DATA_DIR, so a wrong working tree, missing config or bad ownership stops it.
const fs = require('node:fs');
const path = require('node:path');
const http = require('node:http');

const config = JSON.parse(fs.readFileSync(path.join(__dirname, 'config', 'app.json'), 'utf8'));
const greeting = JSON.parse(fs.readFileSync(path.join(__dirname, 'shared', 'greeting.json'), 'utf8'));
const dataDir = process.env.DATA_DIR || path.join(__dirname, 'data');
fs.writeFileSync(path.join(dataDir, 'started.txt'), new Date().toISOString() + '\n');

const server = http.createServer((req, res) => {
  const send = (code, body) => { res.writeHead(code, { 'Content-Type': 'application/json' }); res.end(JSON.stringify(body)); };
  if (req.url === '/healthz') return send(200, { status: 'ok' });
  return send(200, { shop: config.shop, greeting: greeting.text });
});
server.listen(Number(process.env.PORT || 3000), '0.0.0.0', () => console.log('orders listening'));
process.on('SIGTERM', () => server.close(() => process.exit(0)));
