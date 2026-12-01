"use client"

import * as React from "react"
import Link from "next/link"
import { useProgress } from "@/lib/progress"

export interface LessonDot {
  id: string
  href: string
}

interface Props {
  lessons: LessonDot[]
  currentId: string
  courseCode: string
  courseTitle: string
  courseSlug: string
  lessonTitle: string
}

const LAST_LESSON_KEY = "last-lesson"

export interface LastLesson {
  id: string
  title: string
  courseCode: string
  courseTitle: string
  courseSlug: string
  href: string
  visitedAt: string
}

export function LessonJourneyBar({ lessons, currentId, courseCode, courseTitle, courseSlug, lessonTitle }: Props) {
  const progress = useProgress()
  const currentIdx = lessons.findIndex((l) => l.id === currentId)

  // Persist last-visited lesson
  React.useEffect(() => {
    const current = lessons[currentIdx]
    if (!current) return
    try {
      const record: LastLesson = {
        id: currentId,
        title: lessonTitle,
        courseCode,
        courseTitle,
        courseSlug,
        href: current.href,
        visitedAt: new Date().toISOString(),
      }
      window.localStorage.setItem(LAST_LESSON_KEY, JSON.stringify(record))
    } catch {}
  }, [currentId, currentIdx, courseCode, courseTitle, courseSlug, lessonTitle, lessons])

  const total = lessons.length
  const displayIdx = currentIdx >= 0 ? currentIdx + 1 : 1

  return (
    <div
      style={{
        background: "var(--ll-desk)",
        borderBottom: "1px solid color-mix(in srgb, var(--ll-pencil-mark) 70%, transparent)",
        padding: "10px 20px",
        display: "flex",
        alignItems: "center",
        gap: 12,
        // Bleed edge-to-edge beyond the article's padding
        marginInline: "calc(-1 * var(--article-px, 20px))",
        marginTop: "calc(-1 * var(--article-gap, 32px))",
      }}
    >
      {/* Course label */}
      <Link
        href={`/courses/${courseSlug}/`}
        title={courseTitle}
        style={{
          fontFamily: "var(--font-mono)",
          fontSize: 11,
          fontWeight: 500,
          letterSpacing: "0.08em",
          textTransform: "uppercase",
          color: "var(--ll-marker)",
          textDecoration: "none",
          whiteSpace: "nowrap",
          flexShrink: 0,
        }}
      >
        {courseCode}
      </Link>

      {/* Dot track */}
      <div
        role="list"
        aria-label={`Lesson ${displayIdx} of ${total}`}
        style={{
          display: "flex",
          alignItems: "center",
          gap: 3,
          flex: 1,
          overflowX: "auto",
          overflowY: "visible",
          scrollbarWidth: "none",
          padding: "4px 0",
        }}
      >
        {lessons.map((l, i) => {
          const isCurrent = l.id === currentId
          const isDone = !!progress.lessons[l.id]?.done
          const isUpcoming = i > currentIdx

          let bg: string
          if (isDone && !isCurrent) bg = "var(--ll-green)"
          else if (isCurrent) bg = "var(--ll-marker)"
          else if (isUpcoming) bg = "var(--ll-pencil-mark)"
          else bg = "color-mix(in srgb, var(--ll-green) 60%, var(--ll-pencil-mark))"

          return (
            <Link
              key={l.id}
              href={l.href}
              role="listitem"
              aria-current={isCurrent ? "page" : undefined}
              aria-label={`Lesson ${i + 1}${isDone ? " (done)" : ""}${isCurrent ? " (current)" : ""}`}
              style={{
                display: "block",
                flexShrink: 0,
                height: isCurrent ? 10 : 6,
                width: isCurrent ? 20 : 6,
                borderRadius: 99,
                background: bg,
                opacity: isUpcoming && !isCurrent ? 0.45 : 1,
                transition: "opacity 0.15s, width 0.2s, height 0.2s, background 0.2s",
              }}
            />
          )
        })}
      </div>

      {/* Counter */}
      <span
        style={{
          fontFamily: "var(--font-mono)",
          fontSize: 11,
          color: "var(--ll-ink-soft)",
          whiteSpace: "nowrap",
          flexShrink: 0,
        }}
      >
        {displayIdx}&thinsp;/&thinsp;{total}
      </span>
    </div>
  )
}
