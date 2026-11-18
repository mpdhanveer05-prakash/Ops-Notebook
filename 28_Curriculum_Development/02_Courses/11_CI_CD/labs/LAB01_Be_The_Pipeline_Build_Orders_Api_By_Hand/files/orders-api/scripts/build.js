"use strict";
// "Build" step for the stand-in: copy src/ to dist/ and write build-info.json.
// A real TypeScript or bundler build would go here; the pipeline shape is the same.
const fs = require("node:fs");
const path = require("node:path");

const root = path.join(__dirname, "..");
const dist = path.join(root, "dist");
fs.rmSync(dist, { recursive: true, force: true });
fs.mkdirSync(dist, { recursive: true });
fs.cpSync(path.join(root, "src"), path.join(dist, "src"), { recursive: true });
const pkg = require("../package.json");
const info = {
  name: pkg.name,
  version: process.env.APP_VERSION || pkg.version,
  commit: process.env.GIT_SHA || "unknown",
};
fs.writeFileSync(path.join(dist, "build-info.json"), JSON.stringify(info, null, 2) + "\n");
console.log(`built ${info.name} ${info.version} (${info.commit}) into dist/`);
