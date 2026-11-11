// Works around a Next.js 16 static-export bug on Windows.
// Segment prefetch files should be written as `__next.<seg>.<seg>.__PAGE__.txt`
// (next/dist/shared/lib/segment-cache: convertSegmentPathToStaticExportFilename joins with "."),
// but on Windows the segment path uses "\" so they land in nested folders like
// `__next.modules/$d$slug/__PAGE__.txt`, and client navigation prefetches 404.
// This flattens those folders back into dotted filenames. It is a no-op on Linux/macOS builds.
import fs from "node:fs"
import path from "node:path"

const OUT = path.resolve(process.argv[2] || "out")
let fixed = 0

function flatten(dir, prefix, parentDir) {
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name)
    const name = `${prefix}.${entry.name}`
    if (entry.isDirectory()) flatten(full, name, parentDir)
    else {
      fs.renameSync(full, path.join(parentDir, name))
      fixed++
    }
  }
  fs.rmdirSync(dir)
}

function walk(dir) {
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    if (!entry.isDirectory()) continue
    const full = path.join(dir, entry.name)
    if (entry.name.startsWith("__next.")) flatten(full, entry.name, dir)
    else if (entry.name !== "_next" && entry.name !== "pagefind") walk(full)
  }
}

if (fs.existsSync(OUT)) walk(OUT)
if (fixed) console.log(`fix-export-windows: flattened ${fixed} prefetch files`)
