"use strict";
// Turn a node:test JUnit report into GitHub annotations (::error ...) and a Markdown summary.
// Usage: node scripts/report-failures.js reports/junit.xml
// No dependencies: the JUnit file written by `node --test --test-reporter=junit` is simple enough
// to read with a regular expression. Exit code is always 0; the test step decides pass or fail.
const fs = require("node:fs");
const path = require("node:path");

function decode(text) {
  return text
    .replace(/&#10;/g, "\n")
    .replace(/&quot;/g, '"')
    .replace(/&lt;/g, "<")
    .replace(/&gt;/g, ">")
    .replace(/&amp;/g, "&");
}

function parse(xml) {
  const cases = [];
  const re = /<testcase\b([^>]*?)(\/>|>([\s\S]*?)<\/testcase>)/g;
  let m;
  while ((m = re.exec(xml)) !== null) {
    const attrs = {};
    for (const a of m[1].matchAll(/(\w+)="([^"]*)"/g)) attrs[a[1]] = decode(a[2]);
    const body = m[3] || "";
    const failure = /<failure\b[^>]*message="([^"]*)"/.exec(body);
    const skipped = /<skipped\b/.test(body);
    cases.push({
      name: attrs.name,
      file: attrs.file ? path.relative(process.cwd(), attrs.file).split(path.sep).join("/") : "",
      failed: Boolean(failure),
      skipped,
      message: failure ? decode(failure[1]).split("\n")[0] : "",
    });
  }
  return cases;
}

function main(file) {
  const cases = parse(fs.readFileSync(file, "utf8"));
  const failed = cases.filter((c) => c.failed);
  for (const c of failed) {
    const loc = c.file ? `file=${c.file},` : "";
    console.log(`::error ${loc}title=Test failed: ${c.name}::${c.message}`);
  }
  const lines = [
    "### Unit test results",
    "",
    `| Total | Passed | Failed | Skipped |`,
    `|---|---|---|---|`,
    `| ${cases.length} | ${cases.filter((c) => !c.failed && !c.skipped).length} | ${failed.length} | ${cases.filter((c) => c.skipped).length} |`,
  ];
  for (const c of failed) lines.push("", `- **${c.name}**: ${c.message}`);
  const out = lines.join("\n") + "\n";
  if (process.env.GITHUB_STEP_SUMMARY) fs.appendFileSync(process.env.GITHUB_STEP_SUMMARY, out);
  else process.stdout.write(out);
}

if (require.main === module) main(process.argv[2] || "reports/junit.xml");
module.exports = { parse };
