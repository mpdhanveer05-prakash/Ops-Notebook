"use client"

import * as React from "react"
import { useEngageStore } from "@/lib/progress-store"
import { StudyLog } from "@/components/site/study-log"
import { WeeklyPlan } from "@/components/site/weekly-plan"

export function YourWeekSection() {
  const store = useEngageStore()

  const hasActivity =
    Object.keys(store.log).length > 0 ||
    store.plan !== null

  if (!hasActivity) return null

  return (
    <section
      style={{
        borderBottom: "1px solid var(--ll-pencil-mark)",
        background: "var(--ll-paper)",
      }}
    >
      <div
        style={{
          maxWidth: 1240,
          margin: "0 auto",
          padding: "clamp(48px,6cqi,80px) 20px",
          display: "grid",
          gap: 24,
        }}
      >
        {/* Section header */}
        <div style={{ display: "grid", gap: 10 }}>
          <p style={{
            fontFamily: "var(--font-mono)",
            fontSize: 12,
            fontWeight: 500,
            letterSpacing: "0.08em",
            textTransform: "uppercase",
            color: "var(--ll-marker)",
            margin: 0,
          }}>
            Your week
          </p>
          <h2 style={{
            fontFamily: "var(--font-serif)",
            fontWeight: 600,
            fontSize: "clamp(26px,3.6cqi,34px)",
            letterSpacing: "-0.015em",
            lineHeight: 1.15,
            color: "var(--ll-ink)",
            margin: 0,
          }}>
            Keep a steady pace
          </h2>
        </div>

        {/* Study Log + Weekly Plan side by side */}
        <div style={{
          display: "grid",
          gridTemplateColumns: "repeat(auto-fit,minmax(min(100%,480px),1fr))",
          gap: 24,
          alignItems: "start",
        }}>
          <StudyLog />
          <WeeklyPlan />
        </div>
      </div>
    </section>
  )
}
