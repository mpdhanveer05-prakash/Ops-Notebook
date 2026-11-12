// Copy WebAssembly files used by browser practice into public/ so they are self-hosted (no CDN).
import fs from "node:fs"
import path from "node:path"

const files = [["node_modules/sql.js/dist/sql-wasm.wasm", "public/wasm/sql-wasm.wasm"]]
for (const [from, to] of files) {
  fs.mkdirSync(path.dirname(to), { recursive: true })
  fs.copyFileSync(from, to)
}
console.log(`copy-wasm: ${files.length} file(s)`)
