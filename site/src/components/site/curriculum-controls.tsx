"use client"

import * as React from "react"

import { Button } from "@/components/ui/button"
import { Progress } from "@/components/ui/progress"
import { countLessonsDone, setLessonDone, useProgress } from "@/lib/progress"

export function LessonDoneButton({ lessonId }: { lessonId: string }) {
  const p = useProgress()
  const done = !!p.lessons?.[lessonId]?.done
  return (
    <Button variant={done ? "outline" : "default"} onClick={() => setLessonDone(lessonId, !done)} aria-pressed={done}>
      {done ? "Completed ✓ (mark as not done)" : "Mark lesson complete"}
    </Button>
  )
}

export function LessonDoneMark({ lessonId }: { lessonId: string }) {
  const p = useProgress()
  if (!p.lessons?.[lessonId]?.done) return null
  return (
    <span className="font-mono text-xs text-check-ink" aria-label="completed">
      ✓
    </span>
  )
}

export function LessonsProgress({ ids, label }: { ids: string[]; label: string }) {
  const p = useProgress()
  const done = countLessonsDone(p, ids)
  const pct = ids.length ? Math.round((done / ids.length) * 100) : 0
  return (
    <div className="grid gap-1.5">
      <div className="flex items-baseline justify-between font-hand text-sm">
        <span>{label}</span>
        <span className="font-mono text-xs">
          {done} / {ids.length}
        </span>
      </div>
      <Progress value={pct} aria-label={`${label}: ${done} of ${ids.length}`} />
    </div>
  )
}
