import Link from "next/link"

import { Button } from "@/components/ui/button"
import { paths as pathsData, stats, deprecations } from "@/lib/data"
import { PARTS, careerPaths, courses, lessonHref, lessonsOf, totals } from "@/lib/curriculum"
import { SITE } from "@/lib/site"
import { YourWeekSection } from "@/components/site/your-week-section"

const SKILLS = [
  { skill: "Linux",      india: 71, intl: 64 },
  { skill: "AWS",        india: 68, intl: 72 },
  { skill: "Kubernetes", india: 62, intl: 70 },
  { skill: "Docker",     india: 68, intl: 58 },
  { skill: "CI/CD",      india: 58, intl: 61 },
  { skill: "Terraform",  india: 47, intl: 59 },
  { skill: "Python",     india: 44, intl: 52 },
  { skill: "Monitoring", india: 39, intl: 48 },
]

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

function LedgerRow({ label, value }: { label: string; value: string | number }) {
  return (
    <div style={{ display: "flex", alignItems: "baseline", gap: 4, fontFamily: "var(--font-mono)", fontSize: 13.5, lineHeight: 1.6 }}>
      <span style={{ color: "var(--ll-ink-soft)", flexShrink: 0 }}>{label}</span>
      <span style={{ flex: 1, borderBottom: "1px dotted var(--ll-pencil-mark)", margin: "0 4px", position: "relative", top: -3 }} />
      <span style={{ color: "var(--ll-ink)", fontWeight: 500, flexShrink: 0 }}>{value}</span>
    </div>
  )
}

export default async function HomePage() {
  const t = totals()
  const first = courses[0]
  const pathDescMap = new Map(pathsData.paths.map((p) => [p.slug, p]))
  const pathEntries = Object.entries(careerPaths)

  const ledgerRows = [
    { label: "Original lessons",     value: t.lessons },
    { label: "Courses, in six parts", value: t.courses },
    { label: "Hands-on labs",         value: t.labs },
    { label: "Career paths",          value: stats.paths },
    { label: "Verified resources",    value: stats.core_verified + stats.extra_verified },
    { label: "Study hours",           value: `≈ ${t.hours.toLocaleString()}` },
  ]

  return (
    <div>
      <style>{`.path-card-link:hover .path-card{border-color:var(--ll-ink)!important}`}</style>
      {/* ── Hero ─────────────────────────────────────────── */}
      <section
        style={{
          borderBottom: "1px solid var(--ll-pencil-mark)",
          backgroundImage: "linear-gradient(var(--grid-line,color-mix(in srgb,var(--ll-pencil-mark) 55%,transparent)) 1px,transparent 1px),linear-gradient(90deg,var(--grid-line,color-mix(in srgb,var(--ll-pencil-mark) 55%,transparent)) 1px,transparent 1px)",
          backgroundSize: "32px 32px",
        } as React.CSSProperties}
      >
        <div
          style={{
            maxWidth: 1240,
            margin: "0 auto",
            padding: "clamp(40px,8cqi,96px) 20px clamp(40px,8cqi,96px)",
            display: "grid",
            gridTemplateColumns: "repeat(auto-fit,minmax(min(440px,100%),1fr))",
            gap: "clamp(32px,5cqi,72px)",
            alignItems: "end",
          }}
        >
          {/* Left */}
          <div style={{ display: "grid", gap: 24 }}>
            {eyebrow("DevOps · SRE · Cloud · Platform — Free Curriculum")}
            <h1
              style={{
                fontFamily: "var(--font-serif)",
                fontWeight: 600,
                fontSize: "clamp(52px,11cqi,96px)",
                lineHeight: 0.92,
                letterSpacing: "-0.035em",
                color: "var(--ll-ink)",
                margin: 0,
                textWrap: "balance",
              }}
            >
              {SITE.name}
            </h1>
            <p
              style={{
                fontFamily: "var(--font-serif)",
                fontSize: "clamp(20px,2.6cqi,24px)",
                lineHeight: 1.35,
                maxWidth: "30ch",
                color: "var(--ll-ink-soft)",
                fontStyle: "italic",
                margin: 0,
              }}
            >
              Original lessons, in the order the job actually needs them — free, with nothing to sign up for.
            </p>
            <div style={{ display: "flex", flexWrap: "wrap", gap: 10, alignItems: "center" }}>
              <Button asChild size="lg">
                <Link href={lessonHref(first.syllabus.modules[0].lessons[0].id)}>Start learning →</Link>
              </Button>
              <Button asChild size="lg" variant="outline">
                <Link href="/paths/">Find my path</Link>
              </Button>
              <Link
                href="/catalog/"
                style={{ fontFamily: "var(--font-text)", fontSize: 15, fontWeight: 500, color: "var(--ll-ink-soft)", textDecoration: "underline", textUnderlineOffset: 3 }}
              >
                Browse catalog
              </Link>
            </div>
          </div>

          {/* Right — Contents ledger */}
          <div
            style={{
              background: "var(--ll-slip)",
              border: "1px solid var(--ll-pencil-mark)",
              borderRadius: 8,
              padding: "22px 24px",
              fontFamily: "var(--font-mono)",
              fontSize: 13.5,
            }}
          >
            <div style={{ display: "flex", justifyContent: "space-between", alignItems: "baseline", paddingBottom: 10, borderBottom: "1px solid var(--ll-pencil-mark)", marginBottom: 10 }}>
              <span style={{ fontSize: 11.5, fontWeight: 500, letterSpacing: "0.06em", textTransform: "uppercase", color: "var(--ll-ink-muted)" }}>Contents</span>
              <span style={{ fontSize: 11.5, color: "var(--ll-ink-muted)" }}>Rev. {stats.lastVerified}</span>
            </div>
            <div style={{ display: "grid", gap: 2 }}>
              {ledgerRows.map((r) => (
                <LedgerRow key={r.label} label={r.label} value={r.value} />
              ))}
            </div>
            <div style={{ marginTop: 14, paddingTop: 14, borderTop: "1px solid var(--ll-pencil-mark)" }}>
              <p style={{ fontSize: 11, fontWeight: 500, letterSpacing: "0.06em", textTransform: "uppercase", color: "var(--ll-marker)", margin: "0 0 6px" }}>
                Pick up where you left off
              </p>
              <Link
                href={lessonHref(first.syllabus.modules[0].lessons[0].id)}
                style={{ display: "block", fontFamily: "var(--font-serif)", fontWeight: 600, fontSize: 17, color: "var(--ll-ink)", textDecoration: "none", lineHeight: 1.3 }}
              >
                {first.syllabus.title} →
              </Link>
              <p style={{ fontSize: 13, color: "var(--ll-ink-soft)", margin: "4px 0 0" }}>
                {first.id} · Start from lesson 1
              </p>
            </div>
          </div>
        </div>
      </section>

      <YourWeekSection />

      {/* ── 01 — Career paths ───────────────────────────── */}
      <section style={{ maxWidth: 1240, margin: "0 auto", padding: "clamp(48px,6cqi,96px) 20px" }}>
        <div style={{ display: "grid", gap: 32 }}>
          <div style={{ display: "grid", gap: 12 }}>
            {eyebrow("01 — Career paths")}
            <h2
              style={{
                fontFamily: "var(--font-serif)",
                fontWeight: 600,
                fontSize: "clamp(30px,4.6cqi,44px)",
                lineHeight: 1.1,
                letterSpacing: "-0.02em",
                color: "var(--ll-ink)",
                margin: 0,
                textWrap: "balance",
              }}
            >
              Choose the work you want to do
            </h2>
            <p style={{ fontFamily: "var(--font-text)", fontSize: 16.5, lineHeight: 1.6, color: "var(--ll-ink-soft)", maxWidth: "62ch", margin: 0 }}>
              Not the job title — the work you would happily repeat every week. Every path runs seven stages, from first terminal to specialist, built from the same {t.lessons} lessons.
            </p>
          </div>
          <div
            style={{
              display: "grid",
              gridTemplateColumns: "repeat(auto-fill,minmax(270px,1fr))",
              gap: 24,
            }}
          >
            {pathEntries.map(([key, name], i) => {
              const coreCourses = courses.filter((c) => c.paths[key] === "core")
              const hours = courses
                .filter((c) => c.paths[key] === "core" || c.paths[key] === "choice")
                .reduce((s, c) => s + (c.syllabus.estimated_hours || 0), 0)
              const codes = coreCourses.slice(0, 4).map((c) => c.id).join(" ")
              return (
                <Link
                  key={key}
                  href={`/paths/${key}/`}
                  className="path-card-link"
                  style={{ textDecoration: "none", display: "block" }}
                >
                  <div
                    className="path-card"
                    style={{
                      background: "var(--ll-slip)",
                      border: "1px solid var(--ll-pencil-mark)",
                      borderRadius: 8,
                      padding: 24,
                      minHeight: 200,
                      display: "flex",
                      flexDirection: "column",
                      gap: 8,
                      transition: "border-color 0.15s",
                    }}
                  >
                    <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>
                      <span style={{ fontFamily: "var(--font-mono)", fontSize: 12, color: "var(--ll-pencil-text)" }}>
                        P{i + 1}
                      </span>
                    </div>
                    <h3
                      style={{
                        fontFamily: "var(--font-serif)",
                        fontWeight: 600,
                        fontSize: 22,
                        lineHeight: 1.2,
                        color: "var(--ll-ink)",
                        margin: 0,
                        textWrap: "balance",
                      }}
                    >
                      {name}
                    </h3>
                    <p style={{ fontFamily: "var(--font-text)", fontSize: 15, lineHeight: 1.5, color: "var(--ll-ink-soft)", margin: 0, flex: 1 }}>
                      {PATH_TAGLINES[key] ?? pathDescMap.get(key)?.summary.split(/[:.]/)[0] + "."}
                    </p>
                    <div
                      style={{
                        paddingTop: 12,
                        borderTop: "1px dashed var(--ll-pencil-mark)",
                        fontFamily: "var(--font-mono)",
                        fontSize: 12,
                        color: "var(--ll-pencil-text)",
                        display: "flex",
                        justifyContent: "space-between",
                        flexWrap: "wrap",
                        gap: 4,
                      }}
                    >
                      <span>7 stages · {hours} h</span>
                      <span>{codes}</span>
                    </div>
                  </div>
                </Link>
              )
            })}
          </div>
        </div>
      </section>

      {/* ── 02 — Job market ─────────────────────────────── */}
      <section
        style={{
          borderTop: "1px solid var(--ll-pencil-mark)",
          borderBottom: "1px solid var(--ll-pencil-mark)",
          background: "var(--ll-paper)",
        }}
      >
        <div
          style={{
            maxWidth: 1240,
            margin: "0 auto",
            padding: "clamp(48px,6cqi,96px) 20px",
            display: "grid",
            gridTemplateColumns: "repeat(auto-fit,minmax(min(360px,100%),1fr))",
            gap: "clamp(32px,5cqi,56px)",
          }}
        >
          {/* Left */}
          <div style={{ display: "grid", gap: 16, alignContent: "start" }}>
            {eyebrow("02 — Job market")}
            <h2
              style={{
                fontFamily: "var(--font-serif)",
                fontWeight: 600,
                fontSize: "clamp(30px,4cqi,40px)",
                lineHeight: 1.1,
                letterSpacing: "-0.02em",
                color: "var(--ll-ink)",
                margin: 0,
                textWrap: "balance",
              }}
            >
              What employers actually hire for
            </h2>
            <p style={{ fontFamily: "var(--font-text)", fontSize: 15, lineHeight: 1.6, color: "var(--ll-ink-soft)", margin: 0 }}>
              We read {stats.postings} DevOps, SRE and cloud job postings and counted the skills they named. The course order follows this, not the hype cycle.
            </p>
            <div style={{ display: "flex", gap: 12, alignItems: "center", fontFamily: "var(--font-mono)", fontSize: 13.5 }}>
              <span style={{ display: "flex", alignItems: "center", gap: 6 }}>
                <span style={{ width: 14, height: 10, background: "var(--ll-marker)", borderRadius: 2, flexShrink: 0 }} />
                <span style={{ color: "var(--ll-ink-soft)" }}>India · 214</span>
              </span>
              <span style={{ display: "flex", alignItems: "center", gap: 6 }}>
                <span style={{ width: 14, height: 10, background: "var(--ll-ink-soft)", borderRadius: 2, flexShrink: 0 }} />
                <span style={{ color: "var(--ll-ink-soft)" }}>International · 167</span>
              </span>
            </div>
          </div>

          {/* Right — skill bars */}
          <div
            style={{
              background: "var(--ll-slip)",
              border: "1px solid var(--ll-pencil-mark)",
              borderRadius: 8,
              padding: "20px 24px",
            }}
          >
            <div style={{ display: "grid", gap: 12 }}>
              {SKILLS.map((s) => (
                <div
                  key={s.skill}
                  style={{
                    display: "grid",
                    gridTemplateColumns: "92px 1fr",
                    alignItems: "center",
                    gap: 10,
                  }}
                >
                  <span style={{ fontFamily: "var(--font-mono)", fontSize: 11.5, color: "var(--ll-ink-soft)", textAlign: "right" }}>
                    {s.skill}
                  </span>
                  <div style={{ display: "grid", gap: 3 }}>
                    <div style={{ display: "flex", alignItems: "center", gap: 4 }}>
                      <div
                        style={{
                          height: 9,
                          width: `${(s.india / 80) * 82}%`,
                          background: "var(--ll-marker)",
                          borderRadius: 2,
                          transition: "width 0.3s",
                        }}
                      />
                      <span style={{ fontFamily: "var(--font-mono)", fontSize: 11.5, color: "var(--ll-ink-soft)" }}>{s.india}%</span>
                    </div>
                    <div style={{ display: "flex", alignItems: "center", gap: 4 }}>
                      <div
                        style={{
                          height: 9,
                          width: `${(s.intl / 80) * 82}%`,
                          background: "var(--ll-ink-soft)",
                          borderRadius: 2,
                          transition: "width 0.3s",
                        }}
                      />
                      <span style={{ fontFamily: "var(--font-mono)", fontSize: 11.5, color: "var(--ll-ink-soft)" }}>{s.intl}%</span>
                    </div>
                  </div>
                </div>
              ))}
            </div>
            <p
              style={{
                fontFamily: "var(--font-mono)",
                fontSize: 11.5,
                color: "var(--ll-pencil-text)",
                marginTop: 16,
                borderTop: "1px solid var(--ll-pencil-mark)",
                paddingTop: 10,
              }}
            >
              % of postings naming the skill · collected Oct 2026
            </p>
          </div>
        </div>
      </section>

      {/* ── 03 — What's changed ─────────────────────────── */}
      <section style={{ maxWidth: 1240, margin: "0 auto", padding: "clamp(48px,6cqi,96px) 20px" }}>
        <div style={{ display: "grid", gap: 32 }}>
          <div style={{ display: "grid", gap: 12 }}>
            {eyebrow("03 — What's changed")}
            <h2
              style={{
                fontFamily: "var(--font-serif)",
                fontWeight: 600,
                fontSize: "clamp(30px,4.6cqi,44px)",
                lineHeight: 1.1,
                letterSpacing: "-0.02em",
                color: "var(--ll-ink)",
                margin: 0,
                textWrap: "balance",
              }}
            >
              Retired since your tutorial was written
            </h2>
          </div>
          <div
            style={{
              display: "grid",
              gridTemplateColumns: "repeat(auto-fill,minmax(260px,1fr))",
              gap: 24,
            }}
          >
            {deprecations.slice(0, 4).map((d) => (
              <div
                key={d.id}
                style={{
                  background: "var(--ll-slip)",
                  border: "1px solid var(--ll-pencil-mark)",
                  borderRadius: 8,
                  padding: 24,
                  display: "flex",
                  flexDirection: "column",
                  gap: 10,
                }}
              >
                <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
                  <span
                    style={{
                      fontFamily: "var(--font-mono)",
                      fontSize: 11.5,
                      fontWeight: 500,
                      letterSpacing: "0.04em",
                      textTransform: "uppercase",
                      color: "var(--ll-marker)",
                      border: "1px solid var(--ll-marker)",
                      borderRadius: 3,
                      padding: "1px 6px",
                    }}
                  >
                    {d.status}
                  </span>
                  {(d.effective || d.announced) && (
                    <span style={{ fontFamily: "var(--font-mono)", fontSize: 11.5, color: "var(--ll-pencil-text)" }}>
                      {d.effective ?? d.announced}
                    </span>
                  )}
                </div>
                <h3
                  style={{
                    fontFamily: "var(--font-serif)",
                    fontWeight: 600,
                    fontSize: 20,
                    color: "var(--ll-marker)",
                    textDecoration: "line-through",
                    textDecorationThickness: 2,
                    margin: 0,
                    lineHeight: 1.2,
                  }}
                >
                  {d.technology}
                </h3>
                <p style={{ fontFamily: "var(--font-text)", fontSize: 14.5, lineHeight: 1.5, color: "var(--ll-ink-soft)", margin: 0, flex: 1 }}>
                  {d.change.length > 120 ? d.change.slice(0, 120) + "…" : d.change}
                </p>
                {d.replacement_or_action && (
                  <div
                    style={{
                      paddingTop: 10,
                      borderTop: "1px dashed var(--ll-pencil-mark)",
                      fontFamily: "var(--font-mono)",
                      fontSize: 11.5,
                      color: "var(--ll-pencil-text)",
                    }}
                  >
                    <span style={{ marginRight: 4 }}>USE INSTEAD ·</span>
                    <strong style={{ color: "var(--ll-ink-soft)" }}>{d.replacement_or_action.slice(0, 60)}</strong>
                  </div>
                )}
              </div>
            ))}
          </div>
        </div>
      </section>

      {/* ── Footer note ─────────────────────────────────── */}
      <footer
        style={{
          borderTop: "1px solid var(--ll-pencil-mark)",
          background: "var(--ll-slip)",
          padding: "28px 20px",
          fontFamily: "var(--font-mono)",
          fontSize: 12.5,
          lineHeight: 1.7,
          color: "var(--ll-ink-soft)",
          display: "flex",
          justifyContent: "space-between",
          flexWrap: "wrap",
          gap: 8,
          maxWidth: "100%",
        }}
      >
        <span>No account. No cookies. Your progress stays in this browser.</span>
        <span>
          Lessons CC BY 4.0 · Code MIT · Last verified{" "}
          <Link href="/catalog/" style={{ color: "inherit", textDecoration: "underline" }}>
            {stats.lastVerified}
          </Link>
        </span>
      </footer>
    </div>
  )
}
