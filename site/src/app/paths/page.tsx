import type { Metadata } from "next"
import Link from "next/link"

import { paths as pathsData } from "@/lib/data"
import { careerPaths, courses } from "@/lib/curriculum"

export const metadata: Metadata = { title: "Career paths", description: "Seven career paths built from the same shared courses." }

const PATH_TAGLINES: Record<string, string> = {
  devops:        "Automate the path from code to production: CI/CD, containers, Kubernetes and cloud.",
  sre:           "Keep services reliable at scale — SLOs, alerting, incident response, toil elimination.",
  platform:      "Build the internal developer platform other teams deploy on.",
  cloud:         "Design, build and operate cloud infrastructure on AWS, Azure or GCP.",
  devsecops:     "Integrate security into the delivery lifecycle without slowing teams down.",
  infrastructure:"Run and automate core infrastructure: Linux, networking, storage.",
  "cloud-devops": "A DevOps engineer specialised in cloud-native CI/CD and infrastructure.",
}

function eyebrow(text: string) {
  return (
    <p style={{ fontFamily: "var(--font-mono)", fontSize: 12, fontWeight: 500, letterSpacing: "0.08em", textTransform: "uppercase", color: "var(--ll-marker)", margin: 0 }}>
      {text}
    </p>
  )
}

export default function PathsPage() {
  const pathDescMap = new Map(pathsData.paths.map((p) => [p.slug, p]))
  const pathEntries = Object.entries(careerPaths)

  return (
    <div style={{ maxWidth: 1240, margin: "0 auto", padding: "clamp(40px,6cqi,72px) clamp(16px,3cqi,40px)" }}>
      {/* Header */}
      <div style={{ display: "grid", gap: 16, marginBottom: "clamp(32px,4cqi,56px)", maxWidth: "60ch" }}>
        {eyebrow("Career paths")}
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
          Seven paths, one curriculum
        </h1>
        <p
          style={{
            fontFamily: "var(--font-text)",
            fontSize: 16.5,
            lineHeight: 1.65,
            color: "var(--ll-ink-soft)",
            margin: 0,
          }}
        >
          Every path starts with the same foundations, then adds the courses that role needs. Switching paths never loses progress — the courses are shared.
        </p>
      </div>

      {/* Grid */}
      <div
        style={{
          display: "grid",
          gridTemplateColumns: "repeat(auto-fill,minmax(min(360px,100%),1fr))",
          gap: 24,
        }}
      >
        {pathEntries.map(([key, name], i) => {
          const core = courses.filter((c) => c.paths[key] === "core")
          const hasChoice = courses.some((c) => c.paths[key] === "choice")
          const hours = core.reduce((s, c) => s + c.syllabus.estimated_hours, 0)
            + (hasChoice ? (courses.find((c) => c.id === "C17")?.syllabus.estimated_hours ?? 0) : 0)
          const desc = PATH_TAGLINES[key] ?? pathDescMap.get(key)?.summary.split(/[:.]/)[0] + "."
          return (
            <Link
              key={key}
              href={`/paths/${key}/`}
              className="path-page-card"
              style={{ textDecoration: "none", display: "block" }}
            >
              <div
                style={{
                  background: "var(--ll-slip)",
                  border: "1px solid var(--ll-pencil-mark)",
                  borderRadius: 8,
                  padding: "24px 24px 20px",
                  display: "flex",
                  flexDirection: "column",
                  gap: 10,
                  minHeight: 220,
                  transition: "border-color 0.15s",
                }}
                className="path-page-inner"
              >
                <span style={{ fontFamily: "var(--font-mono)", fontSize: 12, color: "var(--ll-pencil-text)" }}>P{i + 1}</span>
                <h2
                  style={{
                    fontFamily: "var(--font-serif)",
                    fontWeight: 600,
                    fontSize: 24,
                    lineHeight: 1.2,
                    color: "var(--ll-ink)",
                    margin: 0,
                    textWrap: "balance",
                  }}
                >
                  {name}
                </h2>
                <p style={{ fontFamily: "var(--font-text)", fontSize: 15, lineHeight: 1.5, color: "var(--ll-ink-soft)", margin: 0, flex: 1 }}>
                  {desc}
                </p>
                <div
                  style={{
                    paddingTop: 12,
                    borderTop: "1px dashed var(--ll-pencil-mark)",
                    display: "flex",
                    justifyContent: "space-between",
                    flexWrap: "wrap",
                    gap: 4,
                    fontFamily: "var(--font-mono)",
                    fontSize: 12.5,
                    color: "var(--ll-pencil-text)",
                  }}
                >
                  <span>7 stages · ≈ {hours} h</span>
                  <span style={{ color: "var(--ll-marker)" }}>View path →</span>
                </div>
              </div>
            </Link>
          )
        })}
      </div>
      <style>{`.path-page-card:hover .path-page-inner{border-color:var(--ll-ink)!important}`}</style>
    </div>
  )
}
