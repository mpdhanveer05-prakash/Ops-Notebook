"use client"

import * as React from "react"

import { Checkbox } from "@/components/ui/checkbox"
import { Progress } from "@/components/ui/progress"
import { countDone, setCheckpoint, setResourceDone, useProgress } from "@/lib/progress"

export function DoneCheckbox({ resourceKey, name }: { resourceKey: string; name: string }) {
  const progress = useProgress()
  const done = !!progress.resources[resourceKey]?.done
  return (
    <Checkbox
      checked={done}
      onCheckedChange={(c) => setResourceDone(resourceKey, c === true)}
      aria-label={`Mark “${name}” as done`}
    />
  )
}

export function ResourceProgress({ keys, label }: { keys: string[]; label: string }) {
  const progress = useProgress()
  const done = countDone(progress, keys)
  const pct = keys.length ? Math.round((done / keys.length) * 100) : 0
  return (
    <div className="grid gap-1.5">
      <div className="flex items-baseline justify-between font-hand text-sm">
        <span>{label}</span>
        <span className="font-mono text-xs">
          {done} / {keys.length}
        </span>
      </div>
      <Progress value={pct} aria-label={`${label}: ${done} of ${keys.length}`} />
    </div>
  )
}

export const CHECKPOINTS = [
  { title: "Read", detail: "Read this guide: overview, concepts and why it matters." },
  { title: "Study", detail: "Work through the core resources in order." },
  { title: "Lab", detail: "Do at least one hands-on exercise below." },
  { title: "Build", detail: "Build or extend the related portfolio project." },
  { title: "Prove", detail: "Write a short note or link evidence of what you can now do." },
] as const

export function CheckpointList({ moduleId }: { moduleId: string }) {
  const progress = useProgress()
  const marks = progress.modules[moduleId]?.checkpoints ?? []
  const done = CHECKPOINTS.filter((_, i) => marks[i]).length
  return (
    <div className="grid gap-3">
      <Progress value={(done / CHECKPOINTS.length) * 100} aria-label={`${done} of ${CHECKPOINTS.length} checkpoints`} />
      <ol className="grid gap-2 sm:grid-cols-5">
        {CHECKPOINTS.map((c, i) => {
          const id = `cp-${moduleId}-${i}`
          return (
            <li key={c.title} className="flex items-start gap-2 sm:flex-col">
              <Checkbox
                id={id}
                checked={!!marks[i]}
                onCheckedChange={(v) => setCheckpoint(moduleId, i, v === true, CHECKPOINTS.length)}
              />
              <label htmlFor={id} className="grid gap-0.5">
                <span className="font-hand font-bold">
                  <span className="font-mono text-xs text-pencil-text">0{i + 1}</span> {c.title}
                </span>
                <span className="prose-text text-sm text-ink-soft">{c.detail}</span>
              </label>
            </li>
          )
        })}
      </ol>
      <p className="font-hand text-sm text-pencil-text">
        {done} of {CHECKPOINTS.length} checkpoints · saved in this browser
      </p>
    </div>
  )
}
