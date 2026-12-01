import type { Metadata } from "next"
import Link from "next/link"
import { Suspense } from "react"

import { CourseProgress, ProgressTotal } from "@/components/site/curriculum-controls"
import { PARTS, courses, lessonsOf, totals, writtenCount } from "@/lib/curriculum"
import { CoursesViewToggle } from "@/components/site/courses-view-toggle"

export const metadata: Metadata = {
  title: "Courses",
  description: "Twenty-eight original courses from computer basics to production engineering.",
}

const PART_BLURBS: Record<string, string> = {
  A: "The bedrock. Linux, networking, scripting, storage and databases before any cloud provider.",
  B: "Code, version control, containers and infrastructure-as-code at a professional level.",
  C: "CI/CD pipelines, Kubernetes, monitoring, incident response and GitOps in production.",
  D: "Architectures, managed services and cost discipline on AWS, Azure and Google Cloud.",
  E: "SRE practices, platform engineering, security engineering and ML systems.",
  F: "FinOps, AI/ML platforms and next-generation infrastructure patterns.",
}

function eyebrow(text: string) {
  return (
    <p style={{ fontFamily: "var(--font-mono)", fontSize: 12, fontWeight: 500, letterSpacing: "0.08em", textTransform: "uppercase", color: "var(--ll-marker)", margin: 0 }}>
      {text}
    </p>
  )
}

export default function CoursesPage() {
  const t = totals()
  const allIds = courses.flatMap((c) => lessonsOf(c).map((l) => l.id))

  return (
    <div>
      {/* ── Page header ─────────────────────────────────── */}
      <div
        style={{
          borderBottom: "1px solid var(--ll-pencil-mark)",
          background: "var(--ll-desk)",
          padding: "clamp(32px,5cqi,56px) clamp(16px,3cqi,40px) 0",
          maxWidth: "100%",
        }}
      >
        <div style={{ maxWidth: 1240, margin: "0 auto" }}>
          <div style={{ display: "grid", gap: 16, paddingBottom: 28 }}>
            {eyebrow("Curriculum")}
            <h1
              style={{
                fontFamily: "var(--font-serif)",
                fontWeight: 600,
                fontSize: "clamp(36px,6cqi,56px)",
                lineHeight: 0.95,
                letterSpacing: "-0.03em",
                color: "var(--ll-ink)",
                margin: 0,
              }}
            >
              {t.courses} courses, six parts
            </h1>
            <p
              style={{
                fontFamily: "var(--font-serif)",
                fontStyle: "italic",
                fontSize: "clamp(17px,2cqi,20px)",
                lineHeight: 1.4,
                color: "var(--ll-ink-soft)",
                maxWidth: "56ch",
                margin: 0,
              }}
            >
              {t.lessons} lessons and {t.labs} hands-on labs, about {t.hours.toLocaleString()} hours of study. Everything written and maintained by us.
            </p>
            {/* Stats row */}
            <div
              style={{
                display: "flex",
                flexWrap: "wrap",
                gap: "8px 24px",
                fontFamily: "var(--font-mono)",
                fontSize: 13.5,
                color: "var(--ll-ink-soft)",
              }}
            >
              <span><strong style={{ color: "var(--ll-ink)" }}>{t.courses}</strong> courses</span>
              <span><strong style={{ color: "var(--ll-ink)" }}>{t.lessons}</strong> lessons</span>
              <span><strong style={{ color: "var(--ll-ink)" }}>{t.labs}</strong> labs</span>
              <span><strong style={{ color: "var(--ll-ink)" }}>≈ {t.hours.toLocaleString()}</strong> h</span>
              <span>
                <ProgressTotal ids={allIds} /> completed
              </span>
            </div>
          </div>

          {/* Part nav chips */}
          <nav
            aria-label="Parts"
            style={{
              display: "flex",
              gap: 4,
              flexWrap: "wrap",
              paddingBottom: 0,
            }}
          >
            {Object.entries(PARTS).map(([letter, name]) => (
              <a
                key={letter}
                href={`#part-${letter}`}
                className="part-chip"
                style={{
                  fontFamily: "var(--font-mono)",
                  fontSize: 12.5,
                  fontWeight: 500,
                  color: "var(--ll-ink-soft)",
                  textDecoration: "none",
                  padding: "7px 12px",
                  borderRadius: "5px 5px 0 0",
                  border: "1px solid transparent",
                  borderBottom: "none",
                  letterSpacing: "0.02em",
                  whiteSpace: "nowrap",
                  transition: "color 0.1s, background 0.1s",
                  display: "inline-flex",
                  alignItems: "center",
                  gap: 6,
                }}
              >
                <span style={{ color: "var(--ll-marker)", fontWeight: 700 }}>{letter}</span>
                <span>{name}</span>
              </a>
            ))}
          </nav>
          <style>{`.part-chip:hover{color:var(--ll-ink)!important;background:var(--ll-slip)!important;border-color:var(--ll-pencil-mark)!important}`}</style>
        </div>
      </div>

      {/* ── Sticky nav ──────────────────────────────────── */}
      <div
        style={{
          position: "sticky",
          top: 56,
          zIndex: 30,
          background: "var(--ll-desk)",
          borderBottom: "1px solid var(--ll-pencil-mark)",
        }}
      >
        <div
          style={{
            maxWidth: 1240,
            margin: "0 auto",
            padding: "0 clamp(16px,3cqi,40px)",
            display: "flex",
            gap: 2,
            overflowX: "auto",
          }}
        >
          {Object.entries(PARTS).map(([letter]) => {
            const count = courses.filter((c) => c.part === letter).length
            return (
              <a
                key={letter}
                href={`#part-${letter}`}
                style={{
                  fontFamily: "var(--font-mono)",
                  fontSize: 12,
                  fontWeight: 600,
                  color: "var(--ll-ink-soft)",
                  textDecoration: "none",
                  padding: "10px 10px",
                  whiteSpace: "nowrap",
                  flexShrink: 0,
                  letterSpacing: "0.03em",
                  borderBottom: "2px solid transparent",
                  transition: "color 0.1s, border-color 0.1s",
                }}
                className="sticky-chip"
              >
                {letter} · {count}
              </a>
            )
          })}
        </div>
        <style>{`.sticky-chip:hover{color:var(--ll-marker)!important;border-bottom-color:var(--ll-marker)!important}`}</style>
      </div>

      {/* ── View toggle (List / Map) ─────────────────────── */}
      <div style={{ maxWidth: 1240, margin: "0 auto", padding: "16px clamp(16px,3cqi,40px) 0" }}>
        <Suspense fallback={null}>
          <CoursesViewToggle />
        </Suspense>
      </div>

      {/* ── Parts ───────────────────────────────────────── */}
      <div style={{ maxWidth: 1240, margin: "0 auto", padding: "0 clamp(16px,3cqi,40px) clamp(48px,6cqi,80px)" }}>
        {Object.entries(PARTS).map(([letter, partName]) => {
          const list = courses.filter((c) => c.part === letter)
          const partLessons = list.flatMap((c) => lessonsOf(c))
          const partHours = list.reduce((s, c) => s + (c.syllabus.estimated_hours || 0), 0)
          return (
            <section
              key={letter}
              id={`part-${letter}`}
              style={{ scrollMarginTop: 112, paddingTop: 56, borderTop: "1px solid var(--ll-pencil-mark)", marginTop: 56 }}
              aria-labelledby={`heading-${letter}`}
            >
              {/* Part header */}
              <div
                style={{
                  display: "grid",
                  gridTemplateColumns: "auto 1fr",
                  gap: "0 24px",
                  alignItems: "start",
                  marginBottom: 32,
                }}
              >
                <span
                  style={{
                    fontFamily: "var(--font-serif)",
                    fontSize: 72,
                    fontWeight: 400,
                    fontStyle: "italic",
                    lineHeight: 0.85,
                    color: "var(--ll-marker)",
                    userSelect: "none",
                    paddingTop: 4,
                  }}
                >
                  {letter}
                </span>
                <div style={{ display: "grid", gap: 6 }}>
                  <h2
                    id={`heading-${letter}`}
                    style={{
                      fontFamily: "var(--font-serif)",
                      fontWeight: 600,
                      fontSize: 28,
                      lineHeight: 1.15,
                      letterSpacing: "-0.015em",
                      color: "var(--ll-ink)",
                      margin: 0,
                    }}
                  >
                    Part {letter}: {partName}
                  </h2>
                  <p style={{ fontFamily: "var(--font-text)", fontSize: 15.5, lineHeight: 1.5, color: "var(--ll-ink-soft)", margin: 0 }}>
                    {PART_BLURBS[letter]}
                  </p>
                  <p style={{ fontFamily: "var(--font-mono)", fontSize: 12.5, color: "var(--ll-pencil-text)", margin: 0 }}>
                    {list.length} courses · {partLessons.length} lessons · ≈ {partHours} h
                  </p>
                </div>
              </div>

              {/* Course cards */}
              <div
                style={{
                  display: "grid",
                  gridTemplateColumns: "repeat(auto-fill,minmax(min(380px,100%),1fr))",
                  gap: 16,
                }}
              >
                {list.map((c) => {
                  const ids = lessonsOf(c).map((l) => l.id)
                  const w = writtenCount(c)
                  return (
                    <div
                      key={c.id}
                      style={{
                        background: "var(--ll-slip)",
                        border: "1px solid var(--ll-pencil-mark)",
                        borderRadius: 8,
                        padding: "18px 20px",
                        display: "flex",
                        flexDirection: "column",
                        gap: 12,
                      }}
                    >
                      {/* Top row: code badge + level badge */}
                      <div style={{ display: "flex", flexWrap: "wrap", gap: 6, alignItems: "center" }}>
                        <span
                          style={{
                            fontFamily: "var(--font-mono)",
                            fontSize: 11.5,
                            fontWeight: 600,
                            color: "var(--ll-desk)",
                            background: "var(--ll-ink)",
                            borderRadius: 4,
                            padding: "2px 7px",
                            letterSpacing: "0.04em",
                          }}
                        >
                          {c.id}
                        </span>
                        <span
                          style={{
                            fontFamily: "var(--font-mono)",
                            fontSize: 11.5,
                            color: "var(--ll-pencil-text)",
                            border: "1px solid var(--ll-pencil-mark)",
                            borderRadius: 4,
                            padding: "1px 7px",
                          }}
                        >
                          {c.syllabus.entry_level} → {c.syllabus.exit_level}
                        </span>
                        {!w && (
                          <span
                            style={{
                              fontFamily: "var(--font-mono)",
                              fontSize: 11.5,
                              color: "var(--ll-marker)",
                              border: "1px solid var(--ll-marker)",
                              borderRadius: 4,
                              padding: "1px 7px",
                              opacity: 0.8,
                            }}
                          >
                            in development
                          </span>
                        )}
                      </div>

                      {/* Title */}
                      <h3
                        style={{
                          fontFamily: "var(--font-serif)",
                          fontWeight: 600,
                          fontSize: 20,
                          lineHeight: 1.25,
                          color: "var(--ll-ink)",
                          margin: 0,
                        }}
                      >
                        <Link
                          href={`/courses/${c.slug}/`}
                          style={{ color: "inherit", textDecoration: "none" }}
                          className="course-title-link"
                        >
                          {c.syllabus.title}
                        </Link>
                      </h3>

                      {/* Meta row */}
                      <p style={{ fontFamily: "var(--font-mono)", fontSize: 12.5, color: "var(--ll-pencil-text)", margin: 0 }}>
                        {ids.length} lessons · ≈ {c.syllabus.estimated_hours} h
                        {w ? ` · ${w} published` : ""}
                      </p>

                      {/* Progress bar */}
                      <CourseProgress ids={ids} />
                    </div>
                  )
                })}
              </div>
            </section>
          )
        })}
      </div>
      <style>{`.course-title-link:hover{text-decoration:underline!important;text-underline-offset:3px}`}</style>
    </div>
  )
}
