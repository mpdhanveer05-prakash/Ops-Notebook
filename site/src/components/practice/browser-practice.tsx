"use client"

import * as React from "react"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { IndexCard, IndexCardContent, IndexCardHeader, IndexCardTitle } from "@/components/ui/index-card"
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
    return (
      <Alert variant="info">
        <AlertTitle>{title}</AlertTitle>
        <AlertDescription className="prose-text text-sm">
          {summary}. Nothing to install and nothing leaves your device. <em>Coming soon: this practice is being built.</em>
        </AlertDescription>
      </Alert>
    )
  }
  return (
    <IndexCard className="max-w-none">
      <IndexCardHeader>
        <IndexCardTitle>{title}</IndexCardTitle>
      </IndexCardHeader>
      <IndexCardContent className="grid gap-3">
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
      </IndexCardContent>
    </IndexCard>
  )
}
