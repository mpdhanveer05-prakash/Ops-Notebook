'use strict';
const http = require('node:http');

function totalCents(items) {
  return items.reduce((sum, i) => sum + i.qty * i.priceCents, 0);
}

function handler(req, res) {
  if (req.url === '/healthz') {
    res.writeHead(200, { 'content-type': 'text/plain' });
    return res.end('ok');
  }
  if (req.url === '/version') {
    res.writeHead(200, { 'content-type': 'application/json' });
    return res.end(JSON.stringify({ version: process.env.APP_VERSION || 'dev', image: process.env.IMAGE_REF || 'unknown' }));
  }
  res.writeHead(404);
  res.end();
}

if (require.main === module) {
  http.createServer(handler).listen(process.env.PORT || 3000);
}

module.exports = { totalCents, handler };
