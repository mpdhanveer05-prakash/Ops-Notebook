"use client"

import * as React from "react"

import { Button } from "@/components/ui/button"
import { Progress } from "@/components/ui/progress"
import { countLessonsDone, setLessonDone, useProgress } from "@/lib/progress"
import { track, EVENTS } from "@/lib/analytics"

export function LessonDoneButton({ lessonId, courseId }: { lessonId: string; courseId?: string }) {
  const p = useProgress()
  const done = !!p.lessons?.[lessonId]?.done
  return (
    <Button
      variant={done ? "outline" : "default"}
      onClick={() => {
        if (!done) track(EVENTS.LESSON_COMPLETED, { lesson_id: lessonId, course_id: courseId ?? lessonId.split("-")[0] })
        setLessonDone(lessonId, !done)
      }}
      aria-pressed={done}
    >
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

export function CourseProgress({ ids }: { ids: string[] }) {
  const p = useProgress()
  const done = countLessonsDone(p, ids)
  const pct = ids.length ? Math.round((done / ids.length) * 100) : 0
  const complete = pct === 100
  const started = done > 0
  const label = complete ? "Complete" : started ? `${done}/${ids.length}` : "Not started"
  const color = complete ? "var(--ll-check-ink)" : started ? "var(--ll-marker)" : "var(--ll-pencil-text)"
  return (
    <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
      <div style={{ flex: 1 }}>
        <Progress value={pct} aria-label={label} />
      </div>
      <span style={{ fontFamily: "var(--font-mono)", fontSize: 13, color, minWidth: 76, textAlign: "right", flexShrink: 0 }}>
        {label}
      </span>
    </div>
  )
}

export function ProgressTotal({ ids }: { ids: string[] }) {
  const p = useProgress()
  const done = countLessonsDone(p, ids)
  return <span>{done} done</span>
}
