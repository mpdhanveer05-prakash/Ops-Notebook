// Planted weaknesses for C11-LAB26. Training material: do not deploy.
const http = require("http");
const { exec } = require("child_process");
const url = require("url");

http.createServer((req, res) => {
  const dir = url.parse(req.url, true).query.dir || ".";
  // PLANTED: command injection (user input concatenated into a shell command). SAST should flag this.
  exec("ls " + dir, (err, out) => res.end(out));
}).listen(3000);
