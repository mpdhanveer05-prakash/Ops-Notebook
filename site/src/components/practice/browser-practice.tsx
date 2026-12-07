"use client"

import * as React from "react"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { DRILLS, Drill } from "@/components/practice/drills"
import { SqlPlayground } from "@/components/practice/sql-playground"
import { UnitChecker } from "@/components/practice/unit-checker"
import { YamlChecker } from "@/components/practice/yaml-checker"

const RUNTIME: Record<string, string> = {
  linux: "a Linux terminal in your browser",
  "linux-net": "two connected Linux machines in your browser",
  python: "Python in your browser",
  sql: "SQL in your browser",
  checker: "an instant checker",
  simulation: "an interactive simulation",
  drill: "practice drills",
}

/** Engines that are built. Everything else shows a "coming soon" note. */
const AVAILABLE = new Set([...Object.keys(DRILLS), "CHK-YAML", "CHK-UNIT"])

export function BrowserPractice({ runtime, mode, engine, summary, sqlSeed }: { runtime: string; mode: string; engine?: string; summary: string; sqlSeed?: string }) {
  const ready = (engine !== undefined && AVAILABLE.has(engine)) || (runtime === "sql" && Boolean(sqlSeed))
  const title = `${mode === "full" ? "Do this lab in your browser" : "Practise in your browser"} · ${RUNTIME[runtime] ?? runtime}`
  if (!ready) {
    const runtimeLabel = RUNTIME[runtime] ?? runtime
    return (
      <Alert variant="info">
        <AlertTitle>{title}</AlertTitle>
        <AlertDescription className="prose-text text-sm">
          {summary}. This exercise uses {runtimeLabel} — that engine is under active development and not yet available in the browser.
          It will run entirely on your device with nothing to install when it ships.
        </AlertDescription>
      </Alert>
    )
  }
  return (
    <div className="rounded-lg border bg-card p-5 shadow-sm">
      <div className="mb-3 font-script text-[1.4rem] leading-tight font-bold">{title}</div>
      <div className="grid gap-3 min-w-0">
        <p className="prose-text text-sm text-ink-soft">{summary}. Runs entirely in your browser.</p>
        {runtime === "sql" && sqlSeed ? (
          <SqlPlayground seed={sqlSeed} />
        ) : engine === "CHK-YAML" ? (
          <YamlChecker />
        ) : engine === "CHK-UNIT" ? (
          <UnitChecker />
        ) : (
          <Drill engine={engine!} />
        )}
      </div>
    </div>
  )
}
