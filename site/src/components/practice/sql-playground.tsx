"use client"

// SQL runtime (Browser_Practice_Strategy.md §3): SQLite compiled to WebAssembly (sql.js, MIT),
// self-hosted under /wasm. The database lives only in this tab; Reset restores the lab's data.
import * as React from "react"
import type { Database, SqlJsStatic } from "sql.js"

import { Button } from "@/components/ui/button"
import { Textarea } from "@/components/ui/textarea"

const BASE = process.env.NEXT_PUBLIC_BASE_PATH || ""
let sqlPromise: Promise<SqlJsStatic> | null = null
function loadSql() {
  if (!sqlPromise) {
    sqlPromise = import("sql.js").then(({ default: init }) => init({ locateFile: (f: string) => `${BASE}/wasm/${f}` }))
  }
  return sqlPromise
}

interface Result {
  columns: string[]
  values: (string | number | null | Uint8Array)[][]
}

const STARTER = `-- The Brewbase menu and orders from the lab. Try changing this query.
SELECT name, category, price_cents / 100.0 AS price
FROM menu_items
WHERE available = 'yes'
ORDER BY price DESC
LIMIT 5;`

export function SqlPlayground({ seed }: { seed: string }) {
  const db = React.useRef<Database | null>(null)
  const [state, setState] = React.useState<"loading" | "ready" | "error">("loading")
  const [query, setQuery] = React.useState(STARTER)
  const [results, setResults] = React.useState<Result[]>([])
  const [message, setMessage] = React.useState("")
  const id = React.useId()

  const reset = React.useCallback(async () => {
    try {
      const SQL = await loadSql()
      db.current?.close()
      db.current = new SQL.Database()
      db.current.exec(seed)
      setResults([])
      setMessage("Database loaded: tables menu_items and orders.")
      setState("ready")
    } catch (e) {
      setState("error")
      setMessage(`Could not start SQLite in this browser: ${(e as Error).message}`)
    }
  }, [seed])

  React.useEffect(() => {
    // Load the WebAssembly engine once on mount; state is only set from the promise callbacks.
    let cancelled = false
    loadSql()
      .then((SQL) => {
        if (cancelled) return
        db.current = new SQL.Database()
        db.current.exec(seed)
        setMessage("Database loaded: tables menu_items and orders.")
        setState("ready")
      })
      .catch((e: Error) => {
        if (cancelled) return
        setState("error")
        setMessage(`Could not start SQLite in this browser: ${e.message}`)
      })
    return () => {
      cancelled = true
      db.current?.close()
      db.current = null
    }
  }, [seed])

  const run = (e: React.FormEvent) => {
    e.preventDefault()
    if (!db.current) return
    try {
      const out = db.current.exec(query)
      const changed = db.current.getRowsModified()
      setResults(out)
      setMessage(out.length ? `${out.reduce((n, r) => n + r.values.length, 0)} row(s) returned.` : `OK. ${changed} row(s) changed.`)
    } catch (err) {
      setResults([])
      setMessage(`Error: ${(err as Error).message}`)
    }
  }

  return (
    <form onSubmit={run} className="grid gap-3">
      <label htmlFor={id} className="prose-text font-semibold">
        Write SQL and run it against the lab&apos;s database.
      </label>
      <Textarea
        id={id}
        value={query}
        onChange={(e) => setQuery(e.target.value)}
        rows={7}
        spellCheck={false}
        className="font-mono text-sm"
        onKeyDown={(e) => {
          if (e.key === "Enter" && (e.ctrlKey || e.metaKey)) run(e)
        }}
      />
      <div className="flex flex-wrap gap-2">
        <Button type="submit" disabled={state !== "ready"}>
          Run (Ctrl+Enter)
        </Button>
        <Button type="button" variant="outline" onClick={() => void reset()}>
          Reset database
        </Button>
      </div>
      <p className="font-mono text-xs text-pencil-text" aria-live="polite">
        {state === "loading" ? "Starting SQLite..." : message}
      </p>
      {results.map((r, i) => (
        <div key={i} className="overflow-x-auto">
          <table className="border-collapse font-mono text-xs">
            <thead>
              <tr>
                {r.columns.map((c) => (
                  <th key={c} className="border border-pencil-mark bg-paper-shade px-2 py-1 text-start">
                    {c}
                  </th>
                ))}
              </tr>
            </thead>
            <tbody>
              {r.values.slice(0, 200).map((row, j) => (
                <tr key={j}>
                  {row.map((v, k) => (
                    <td key={k} className="border border-pencil-mark px-2 py-1">
                      {v === null ? "NULL" : v instanceof Uint8Array ? `<${v.length} bytes>` : String(v)}
                    </td>
                  ))}
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      ))}
    </form>
  )
}
