"use client"

import * as React from "react"
import Link from "next/link"
import type { LastLesson } from "@/components/site/lesson-journey-bar"

const LAST_LESSON_KEY = "last-lesson"

interface Props {
  defaultHref: string
  defaultTitle: string
  defaultId: string
}

export function ContinueLearning({ defaultHref, defaultTitle, defaultId }: Props) {
  const [last, setLast] = React.useState<LastLesson | null>(null)

  React.useEffect(() => {
    try {
      const raw = window.localStorage.getItem(LAST_LESSON_KEY)
      // eslint-disable-next-line react-hooks/set-state-in-effect
      if (raw) setLast(JSON.parse(raw) as LastLesson)
    } catch {}
  }, [])

  const href = last?.href ?? defaultHref
  const title = last?.title ?? defaultTitle
  const sublabel = last ? `${last.courseCode} · ${last.courseTitle}` : `${defaultId} · Start from lesson 1`
  const eyebrow = last ? "Continue where you left off" : "Pick up where you left off"

  return (
    <div style={{ marginTop: 14, paddingTop: 14, borderTop: "1px solid var(--ll-pencil-mark)" }}>
      <p style={{ fontSize: 11, fontWeight: 500, letterSpacing: "0.06em", textTransform: "uppercase", color: "var(--ll-marker)", margin: "0 0 6px" }}>
        {eyebrow}
      </p>
      <Link
        href={href}
        style={{
          display: "block",
          fontFamily: "var(--font-serif)",
          fontWeight: 600,
          fontSize: 17,
          color: "var(--ll-ink)",
          textDecoration: "none",
          lineHeight: 1.3,
        }}
      >
        {title} →
      </Link>
      <p style={{ fontSize: 13, color: "var(--ll-ink-soft)", margin: "4px 0 0" }}>
        {sublabel}
      </p>
    </div>
  )
}
