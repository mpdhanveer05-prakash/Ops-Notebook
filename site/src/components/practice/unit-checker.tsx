"use client"

// CHK-UNIT (Browser_Practice_Strategy.md §5): check a systemd service unit for the mistakes learners
// make most often. It is a teaching aid, not systemd: `systemd-analyze verify` on a real machine is the
// authority (lesson C02-L11). Rules follow systemd.unit(5), systemd.service(5) and systemd.exec(5).
import * as React from "react"

import { Textarea } from "@/components/ui/textarea"
import { checkUnit } from "@/lib/unit-check"

const STARTER = `[Unit]
Description=Brewbase orders API
After=network.target

[Service]
Type=simpel
User=brewbase
WorkingDirectory=/opt/brewbase
ExecStart=python3 orders_api.py --port 8080
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user
`

export function UnitChecker() {
  const [text, setText] = React.useState(STARTER)
  const id = React.useId()
  const findings = React.useMemo(() => checkUnit(text), [text])
  const errors = findings.filter((f) => f.level === "error").length
  return (
    <div className="grid gap-3">
      <label htmlFor={id} className="prose-text font-semibold">
        Fix this unit file until the checker is happy, or paste your own.
      </label>
      <Textarea id={id} value={text} onChange={(e) => setText(e.target.value)} rows={16} spellCheck={false} className="font-mono text-sm" />
      <div aria-live="polite" className="grid gap-2">
        <p className={errors ? "prose-text text-sm text-check-no" : "prose-text text-sm text-check-ink"}>
          <strong>
            {errors ? `${errors} error(s)` : "No errors"}, {findings.length - errors} warning(s).
          </strong>{" "}
          On a real machine, confirm with <code>systemd-analyze verify</code>.
        </p>
        <ul className="prose-text grid gap-1 text-sm">
          {findings.map((f, i) => (
            <li key={i}>
              <span className={f.level === "error" ? "font-semibold text-check-no" : "font-semibold"}>
                Line {f.line} {f.level}:
              </span>{" "}
              {f.text}
            </li>
          ))}
        </ul>
      </div>
    </div>
  )
}
