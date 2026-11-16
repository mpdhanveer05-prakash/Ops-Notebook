'use strict';
// Dependency-free stand-in for the Brewbase orders-api, used to practise hardening.
// - GET /healthz  -> status, the numeric uid of the process and whether a runtime secret file was found
// - POST /orders  -> appends one line to /tmp/orders.log (needs a writable /tmp, i.e. a tmpfs when the root is read-only)
// - GET /orders   -> returns the lines written so far
const http = require('node:http');
const fs = require('node:fs');

const port = Number(process.env.PORT || 3000);
const secretPath = process.env.DB_PASSWORD_FILE || '/run/secrets/db_password';
const logPath = '/tmp/orders.log';

function secretLoaded() {
  try { return fs.readFileSync(secretPath, 'utf8').trim().length > 0; } catch (e) { return false; }
}

const server = http.createServer((req, res) => {
  const send = (code, body) => { res.writeHead(code, { 'Content-Type': 'application/json' }); res.end(JSON.stringify(body)); };
  if (req.url === '/healthz') {
    return send(200, { status: 'ok', uid: process.getuid(), secret_loaded: secretLoaded() });
  }
  if (req.url === '/orders' && req.method === 'POST') {
    let body = '';
    req.on('data', (chunk) => { body += chunk; if (body.length > 1024) req.destroy(); });
    req.on('end', () => {
      try {
        fs.appendFileSync(logPath, body.replace(/[\r\n]/g, ' ') + '\n');
        send(201, { stored: true });
      } catch (e) {
        send(500, { stored: false, error: e.code });
      }
    });
    return;
  }
  if (req.url === '/orders' && req.method === 'GET') {
    let lines = [];
    try { lines = fs.readFileSync(logPath, 'utf8').split('\n').filter(Boolean); } catch (e) { /* none yet */ }
    return send(200, lines);
  }
  send(404, { error: 'not found' });
});

server.listen(port, '0.0.0.0', () => console.log(`orders-api stand-in listening on ${port}`));
process.on('SIGTERM', () => server.close(() => process.exit(0)));
