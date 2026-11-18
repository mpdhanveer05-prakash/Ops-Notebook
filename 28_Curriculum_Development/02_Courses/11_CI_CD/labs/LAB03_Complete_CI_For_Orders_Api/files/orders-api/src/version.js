"use strict";

const pkg = require("../package.json");

/** Version information: the build can inject APP_VERSION and GIT_SHA. */
function versionInfo(env = process.env) {
  return {
    version: env.APP_VERSION || pkg.version,
    commit: env.GIT_SHA || "unknown",
  };
}

module.exports = { versionInfo };
