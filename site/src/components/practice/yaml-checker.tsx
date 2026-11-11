"use client"

// CHK-YAML (Browser_Practice_Strategy.md §5): parse YAML or JSON in the browser, show the exact error
// position, and show how the parser interpreted each value. Uses the `yaml` package (ISC, YAML 1.2).
import * as React from "react"
import { parseDocument } from "yaml"

import { Textarea } from "@/components/ui/textarea"

const STARTER = `# Brewbase service settings: find and fix the mistakes
service: orders-api
port: 3000
replicas: 2
env:
  - name: LOG_LEVEL
    value: info
  - name: CACHE_URL
     value: valkey://cache:6379
enabled: yes
`

function describe(value: unknown, path = "", out: string[] = []): string[] {
  if (Array.isArray(value)) value.forEach((v, i) => describe(v, `${path}[${i}]`, out))
  else if (value && typeof value === "object") for (const [k, v] of Object.entries(value)) describe(v, path ? `${path}.${k}` : k, out)
  else out.push(`${path || "(document)"} → ${value === null ? "null" : typeof value}: ${JSON.stringify(value)}`)
  return out
}

export function YamlChecker() {
  const [text, setText] = React.useState(STARTER)
  const id = React.useId()
  const doc = React.useMemo(() => parseDocument(text, { prettyErrors: true }), [text])
  const errors = doc.errors
  const warnings = doc.warnings
  const value = errors.length ? undefined : doc.toJS()

  return (
    <div className="grid gap-3">
      <label htmlFor={id} className="prose-text font-semibold">
        Edit the YAML (or paste JSON); it is checked as you type.
      </label>
      <Textarea
        id={id}
        value={text}
        onChange={(e) => setText(e.target.value)}
        rows={12}
        spellCheck={false}
        className="font-mono text-sm"
        aria-describedby={`${id}-result`}
      />
      <div id={`${id}-result`} aria-live="polite" className="grid gap-2">
        {errors.length > 0 ? (
          <ul className="prose-text grid gap-1 text-sm text-check-no">
            {errors.map((e, i) => (
              <li key={i}>
                <strong>
                  Line {e.linePos?.[0].line}, column {e.linePos?.[0].col}:
                </strong>{" "}
                {e.message.split("\n")[0].replace(/ at line \d+, column \d+:?$/, "")}
              </li>
            ))}
          </ul>
        ) : (
          <>
            <p className="prose-text text-sm text-check-ink">
              <strong>Valid YAML.</strong> Here is how a parser reads each value (YAML 1.2: <code>yes</code> stays text, <code>true</code> is
              a boolean):
            </p>
            <pre className="overflow-x-auto rounded border border-pencil-mark bg-paper-shade p-3 font-mono text-xs">{describe(value).join("\n")}</pre>
          </>
        )}
        {warnings.map((w, i) => (
          <p key={i} className="prose-text text-sm">
            Warning: {w.message.split("\n")[0]}
          </p>
        ))}
      </div>
    </div>
  )
}
