"use client"

import * as React from "react"
import skillMapData from "@/data/skill-map.json"
import { useEngageStore } from "@/lib/progress-store"

// ── Types ─────────────────────────────────────────────────────────────

interface MapCourse {
  id: string
  short: string
  needs: string[]
  map: { col: number; row: number }
}

type CourseStatus = "done" | "progress" | "ready" | "later"

// ── Constants ─────────────────────────────────────────────────────────

const NODE_W = 132, NODE_H = 52, COL_STEP = 150, ROW_STEP = 68, PAD = 16
const COURSES = skillMapData as MapCourse[]

// ── Status derivation ─────────────────────────────────────────────────

function deriveDoneCount(courseId: string, doneKeys: string[]): number {
  const prefix = courseId + "-L"
  return doneKeys.filter(k => k.startsWith(prefix)).length
}

function deriveStatus(
  course: MapCourse,
  doneMap: Record<string, number>,
  totalMap: Record<string, number>
): CourseStatus {
  const done = doneMap[course.id] ?? 0
  const total = totalMap[course.id] ?? 0
  if (total > 0 && done >= total) return "done"
  if (done > 0) return "progress"
  const prereqsMet = course.needs.every(prereqId => {
    const pd = doneMap[prereqId] ?? 0
    const pt = totalMap[prereqId] ?? 0
    return pt > 0 && pd / pt >= 0.5
  })
  if (prereqsMet || course.needs.length === 0) return "ready"
  return "later"
}

// ── Node style helpers ────────────────────────────────────────────────

function nodeStyle(status: CourseStatus, selected: boolean, filtered: boolean): React.CSSProperties {
  const base: React.CSSProperties = {
    position: "absolute",
    width: NODE_W,
    height: NODE_H,
    padding: "6px 9px",
    borderRadius: 6,
    display: "flex",
    flexDirection: "column",
    gap: 2,
    cursor: "pointer",
    textAlign: "left",
    opacity: filtered ? 0.3 : 1,
    boxShadow: selected ? "0 0 0 3px var(--ont-bg), 0 0 0 5px var(--ont-ink)" : "none",
    transition: "border-color 0.15s",
  }
  if (status === "done") return { ...base, background: "var(--ont-ok-soft)", border: "1.5px solid var(--ont-ok)", color: "var(--ont-ink)" }
  if (status === "progress") return { ...base, background: "var(--ont-surface)", border: "1.5px solid var(--ont-accent)", color: "var(--ont-ink)" }
  if (status === "ready") return { ...base, background: "var(--ont-raised)", border: "1.5px solid var(--ont-ink)", color: "var(--ont-ink)" }
  return { ...base, background: "var(--ont-bg)", border: "1.5px dashed var(--ont-ink-3)", color: "var(--ont-ink-3)" }
}

function progressFill(status: CourseStatus): string {
  if (status === "done") return "var(--ont-ok)"
  if (status === "progress" || status === "ready") return "var(--ont-accent)"
  return "transparent"
}

// ── ChipToggle ────────────────────────────────────────────────────────

function ChipToggle({ label, active, onClick }: { label: string; active: boolean; onClick: () => void }) {
  return (
    <button
      type="button"
      aria-pressed={active}
      onClick={onClick}
      style={{
        height: 30, padding: "0 12px", borderRadius: 15,
        fontFamily: "var(--font-mono)", fontWeight: 500, fontSize: 12.5,
        whiteSpace: "nowrap",
        border: active ? "1px solid var(--ont-ink)" : "1px solid var(--ont-rule)",
        background: active ? "var(--ont-ink)" : "var(--ont-raised)",
        color: active ? "var(--ont-bg)" : "var(--ont-ink)",
        cursor: "pointer",
      }}
    >
      {label}
    </button>
  )
}

// ── Main component ────────────────────────────────────────────────────

export function SkillMap({ totalMap = {} }: {
  totalMap?: Record<string, number>
}) {
  const store = useEngageStore()
  const [selectedId, setSelectedId] = React.useState<string>("C02")
  const [pathFilter, setPathFilter] = React.useState<string>("all")

  // Compute done counts from store
  const doneKeys = Object.keys(store.log) // This is activity log keys, not done lesson keys
  // We need to check the existing progress store (progress.v1) for lesson done state
  const [v1Done, setV1Done] = React.useState<Record<string, number>>({})
  React.useEffect(() => {
    try {
      const raw = window.localStorage.getItem("progress.v1")
      if (!raw) return
      const parsed = JSON.parse(raw)
      const lessons: Record<string, { done: boolean }> = parsed?.lessons ?? {}
      const doneCounts: Record<string, number> = {}
      for (const [lessonId, v] of Object.entries(lessons)) {
        if (!v.done) continue
        // lessonId format expected: "C16-L07" or similar
        const match = lessonId.match(/^(C\d+)/)
        if (match) {
          doneCounts[match[1]] = (doneCounts[match[1]] ?? 0) + 1
        }
      }
      // eslint-disable-next-line react-hooks/set-state-in-effect
      setV1Done(doneCounts)
    } catch { /* storage unavailable */ }
  }, [])

  const doneMap = v1Done

  // Build status map
  const statusMap = React.useMemo(() => {
    const m: Record<string, CourseStatus> = {}
    for (const c of COURSES) {
      m[c.id] = deriveStatus(c, doneMap, totalMap)
    }
    return m
  }, [doneMap, totalMap])

  // Canvas dimensions
  const maxCol = Math.max(...COURSES.map(c => c.map.col))
  const maxRow = Math.max(...COURSES.map(c => c.map.row))
  const canvasW = PAD + maxCol * COL_STEP + NODE_W + PAD
  const canvasH = PAD + maxRow * ROW_STEP + NODE_H + PAD

  function nodeX(col: number) { return PAD + col * COL_STEP }
  function nodeY(row: number) { return PAD + row * ROW_STEP }

  // Edge data
  const edges = React.useMemo(() => {
    const result: { from: MapCourse; to: MapCourse; path: string }[] = []
    for (const target of COURSES) {
      for (const sourceId of target.needs) {
        const source = COURSES.find(c => c.id === sourceId)
        if (!source) {
          console.warn(`[SkillMap] Missing prerequisite: ${sourceId}`)
          continue
        }
        if (source.map.col >= target.map.col) {
          console.warn(`[SkillMap] Edge not left→right: ${sourceId}→${target.id}`)
          continue
        }
        const x1 = nodeX(source.map.col) + NODE_W
        const y1 = nodeY(source.map.row) + NODE_H / 2
        const x2 = nodeX(target.map.col)
        const y2 = nodeY(target.map.row) + NODE_H / 2
        const mx = x1 + (x2 - x1) / 2
        result.push({
          from: source, to: target,
          path: `M${x1} ${y1} C${mx} ${y1} ${mx} ${y2} ${x2} ${y2}`
        })
      }
    }
    return result
  }, [])

  // Selected course detail
  const selected = COURSES.find(c => c.id === selectedId) ?? COURSES[0]
  const selectedStatus = statusMap[selectedId] ?? "later"
  const selectedDone = doneMap[selectedId] ?? 0
  const selectedTotal = totalMap[selectedId] ?? 0
  const selectedPct = selectedTotal > 0 ? Math.round(selectedDone / selectedTotal * 100) : 0

  // Builds-on and opens-up
  const buildsOn = selected.needs.map(id => COURSES.find(c => c.id === id)).filter(Boolean) as MapCourse[]
  const opensUp = COURSES.filter(c => c.needs.includes(selected.id))

  const isFiltered = (id: string) => pathFilter !== "all" && id !== pathFilter
  const edgeToSelected = (e: { from: MapCourse; to: MapCourse }) =>
    e.from.id === selectedId || e.to.id === selectedId

  // Keyboard roving tabindex (simplified: use arrow keys to navigate)
  function handleNodeKey(e: React.KeyboardEvent, course: MapCourse) {
    if (e.key === "Enter" || e.key === " ") {
      e.preventDefault()
      setSelectedId(course.id)
    } else if (e.key === "ArrowRight") {
      e.preventDefault()
      const nextCol = course.map.col + 1
      const inNextCol = COURSES.filter(c => c.map.col === nextCol)
      if (inNextCol.length) {
        const nearest = inNextCol.reduce((best, c) =>
          Math.abs(c.map.row - course.map.row) < Math.abs(best.map.row - course.map.row) ? c : best
        )
        setSelectedId(nearest.id)
      }
    } else if (e.key === "ArrowLeft") {
      e.preventDefault()
      const prevCol = course.map.col - 1
      const inPrevCol = COURSES.filter(c => c.map.col === prevCol)
      if (inPrevCol.length) {
        const nearest = inPrevCol.reduce((best, c) =>
          Math.abs(c.map.row - course.map.row) < Math.abs(best.map.row - course.map.row) ? c : best
        )
        setSelectedId(nearest.id)
      }
    } else if (e.key === "ArrowUp") {
      e.preventDefault()
      const sameCol = COURSES.filter(c => c.map.col === course.map.col && c.map.row < course.map.row)
      if (sameCol.length) setSelectedId(sameCol[sameCol.length - 1].id)
    } else if (e.key === "ArrowDown") {
      e.preventDefault()
      const sameCol = COURSES.filter(c => c.map.col === course.map.col && c.map.row > course.map.row)
      if (sameCol.length) setSelectedId(sameCol[0].id)
    }
  }

  return (
    <div style={CARD_STYLE}>
      {/* Toolbar */}
      <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", flexWrap: "wrap", gap: 10 }}>
        <div style={{ display: "flex", gap: 6, flexWrap: "wrap" }}>
          <ChipToggle label="All courses" active={pathFilter === "all"} onClick={() => setPathFilter("all")} />
          <ChipToggle label="SRE path" active={pathFilter === "sre"} onClick={() => setPathFilter("sre")} />
          <ChipToggle label="Platform path" active={pathFilter === "platform"} onClick={() => setPathFilter("platform")} />
          <ChipToggle label="Cloud path" active={pathFilter === "cloud"} onClick={() => setPathFilter("cloud")} />
        </div>
        <div style={{ display: "flex", gap: 14, flexWrap: "wrap", fontFamily: "var(--font-mono)", fontSize: 12, color: "var(--ont-ink-2)" }}>
          {[
            { label: "Done", bg: "var(--ont-ok-soft)", border: "1.5px solid var(--ont-ok)" },
            { label: "In progress", bg: "var(--ont-surface)", border: "1.5px solid var(--ont-accent)" },
            { label: "Ready", bg: "var(--ont-raised)", border: "1.5px solid var(--ont-ink)" },
            { label: "Later", bg: "transparent", border: "1.5px dashed var(--ont-ink-3)" },
          ].map(({ label, bg, border }) => (
            <span key={label} style={{ display: "flex", alignItems: "center", gap: 4 }}>
              <span style={{ width: 12, height: 12, borderRadius: 3, background: bg, border, flexShrink: 0 }} />
              {label}
            </span>
          ))}
        </div>
      </div>

      {/* Canvas */}
      <div
        style={{
          overflowX: "auto",
          border: "1px solid var(--ont-rule-2)",
          borderRadius: 6,
          background: `var(--ont-bg) linear-gradient(var(--ont-rule-2) 1px, transparent 1px), linear-gradient(90deg, var(--ont-rule-2) 1px, transparent 1px)`,
          backgroundSize: "24px 24px",
        }}
        role="group"
        aria-label={`Skill map, ${COURSES.length} courses`}
      >
        <div style={{ position: "relative", width: canvasW, height: canvasH, margin: "0 auto" }}>
          {/* SVG edges */}
          <svg
            width={canvasW}
            height={canvasH}
            style={{ position: "absolute", inset: 0 }}
            aria-hidden
          >
            {edges.map((edge, i) => {
              const touching = edgeToSelected(edge)
              const eitherFiltered = isFiltered(edge.from.id) || isFiltered(edge.to.id)
              return (
                <path
                  key={i}
                  d={edge.path}
                  fill="none"
                  stroke={touching ? "var(--ont-accent)" : "var(--ont-ink-3)"}
                  strokeWidth={touching ? 2 : 1.2}
                  opacity={eitherFiltered ? 0.2 : touching ? 1 : 0.6}
                />
              )
            })}
          </svg>

          {/* Nodes */}
          {COURSES.map(course => {
            const status = statusMap[course.id] ?? "later"
            const done = doneMap[course.id] ?? 0
            const total = totalMap[course.id] ?? 1
            const pct = total > 0 ? Math.round(done / total * 100) : 0
            const selected = course.id === selectedId
            const filtered = isFiltered(course.id)
            const x = nodeX(course.map.col)
            const y = nodeY(course.map.row)

            return (
              <button
                key={course.id}
                type="button"
                aria-pressed={selected}
                aria-label={`${course.id} ${course.short}, ${status}, ${done} of ${total} lessons`}
                tabIndex={selected ? 0 : -1}
                onClick={() => setSelectedId(course.id)}
                onKeyDown={e => handleNodeKey(e, course)}
                style={{ ...nodeStyle(status, selected, filtered), left: x, top: y }}
              >
                <div style={{ display: "flex", justifyContent: "space-between", fontFamily: "var(--font-mono)", fontWeight: 600, fontSize: 11, color: "var(--ont-ink-2)" }}>
                  <span>{course.id}</span>
                  <span>{total > 0 ? `${pct}%` : "–"}</span>
                </div>
                <div style={{ fontFamily: "var(--font-text)", fontWeight: 500, fontSize: 12.5, lineHeight: 1.2, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap", maxWidth: "100%" }}>
                  {course.short}
                </div>
                <div style={{ marginTop: "auto", height: 3, borderRadius: 2, background: "var(--ont-rule-2)", overflow: "hidden" }}>
                  <div style={{ height: "100%", width: `${pct}%`, background: progressFill(status), borderRadius: 2 }} />
                </div>
              </button>
            )
          })}
        </div>
      </div>

      {/* Detail panel */}
      <div
        aria-live="polite"
        style={{
          ...INSET_STYLE,
          display: "grid",
          gridTemplateColumns: "repeat(auto-fit,minmax(min(100%,240px),1fr))",
          gap: 16,
        }}
      >
        <div>
          <div style={{ fontFamily: "var(--font-mono)", fontWeight: 500, fontSize: 11, letterSpacing: "0.06em", textTransform: "uppercase", color: "var(--ont-accent)", marginBottom: 4 }}>
            {selected.id} · {selectedStatus.charAt(0).toUpperCase() + selectedStatus.slice(1)}
          </div>
          <div style={{ fontFamily: "var(--font-serif)", fontWeight: 600, fontSize: 19, lineHeight: 1.25, marginBottom: 4 }}>
            {selected.short}
          </div>
          <div style={{ fontFamily: "var(--font-mono)", fontSize: 12.5, color: "var(--ont-ink-2)", marginBottom: 8 }}>
            {selectedDone} of {selectedTotal || "?"} lessons
          </div>
          <a
            href={`/courses/${selected.id.toLowerCase()}/`}
            style={{ fontFamily: "var(--font-text)", fontSize: 14, color: "var(--ont-accent)", textDecoration: "underline" }}
          >
            Open course →
          </a>
        </div>

        <div>
          <div style={LABEL_STYLE}>Builds on</div>
          {buildsOn.length > 0 ? (
            <div style={{ fontFamily: "var(--font-text)", fontSize: 14, color: "var(--ont-ink-2)", marginTop: 4, lineHeight: 1.6 }}>
              {buildsOn.map((c, i) => (
                <span key={c.id}>
                  <button
                    type="button"
                    onClick={() => setSelectedId(c.id)}
                    style={{ background: "none", border: "none", cursor: "pointer", color: "var(--ont-ink-2)", fontFamily: "var(--font-text)", fontSize: 14, padding: 0 }}
                  >
                    {c.id} {c.short} {(doneMap[c.id] ?? 0) > 0 && "✓"}
                  </button>
                  {i < buildsOn.length - 1 && " · "}
                </span>
              ))}
            </div>
          ) : (
            <div style={{ fontFamily: "var(--font-text)", fontSize: 14, color: "var(--ont-ink-2)", marginTop: 4 }}>
              Nothing — a starting point
            </div>
          )}
        </div>

        <div>
          <div style={LABEL_STYLE}>Opens up</div>
          {opensUp.length > 0 ? (
            <div style={{ fontFamily: "var(--font-text)", fontSize: 14, color: "var(--ont-ink-2)", marginTop: 4, lineHeight: 1.6 }}>
              {opensUp.map((c, i) => (
                <span key={c.id}>
                  <button
                    type="button"
                    onClick={() => setSelectedId(c.id)}
                    style={{ background: "none", border: "none", cursor: "pointer", color: "var(--ont-ink-2)", fontFamily: "var(--font-text)", fontSize: 14, padding: 0 }}
                  >
                    {c.id} {c.short}
                  </button>
                  {i < opensUp.length - 1 && " · "}
                </span>
              ))}
            </div>
          ) : (
            <div style={{ fontFamily: "var(--font-text)", fontSize: 14, color: "var(--ont-ink-2)", marginTop: 4 }}>
              The specialist stages
            </div>
          )}
        </div>
      </div>

      {/* Footnote */}
      <p style={{ fontFamily: "var(--font-text)", fontSize: 13, color: "var(--ont-ink-3)", margin: 0 }}>
        Soft prerequisites: nothing is locked. &ldquo;Later&rdquo; means a prerequisite is less than half done. Click any course.
      </p>
    </div>
  )
}

// ── Responsive list fallback (< 760px) ───────────────────────────────

export function SkillMapList({ totalMap = {} }: { totalMap?: Record<string, number> }) {
  const store = useEngageStore()
  const [expanded, setExpanded] = React.useState<string | null>(null)
  const [pathFilter, setPathFilter] = React.useState("all")
  const [v1Done, setV1Done] = React.useState<Record<string, number>>({})

  React.useEffect(() => {
    try {
      const raw = window.localStorage.getItem("progress.v1")
      if (!raw) return
      const parsed = JSON.parse(raw)
      const lessons: Record<string, { done: boolean }> = parsed?.lessons ?? {}
      const doneCounts: Record<string, number> = {}
      for (const [lessonId, v] of Object.entries(lessons)) {
        if (!v.done) continue
        const match = lessonId.match(/^(C\d+)/)
        if (match) doneCounts[match[1]] = (doneCounts[match[1]] ?? 0) + 1
      }
      // eslint-disable-next-line react-hooks/set-state-in-effect
      setV1Done(doneCounts)
    } catch { /* storage unavailable */ }
  }, [])

  const doneMap = v1Done

  const statusMap = React.useMemo(() => {
    const m: Record<string, CourseStatus> = {}
    for (const c of COURSES) m[c.id] = deriveStatus(c, doneMap, totalMap)
    return m
  }, [doneMap, totalMap])

  const maxCol = Math.max(...COURSES.map(c => c.map.col))
  const cols = Array.from({ length: maxCol + 1 }, (_, i) =>
    COURSES.filter(c => c.map.col === i).sort((a, b) => a.map.row - b.map.row)
  )

  function swatchStyle(status: CourseStatus): React.CSSProperties {
    if (status === "done") return { background: "var(--ont-ok-soft)", border: "1.5px solid var(--ont-ok)" }
    if (status === "progress") return { background: "var(--ont-surface)", border: "1.5px solid var(--ont-accent)" }
    if (status === "ready") return { background: "var(--ont-raised)", border: "1.5px solid var(--ont-ink)" }
    return { background: "transparent", border: "1.5px dashed var(--ont-ink-3)" }
  }

  return (
    <div style={CARD_STYLE}>
      {/* Path chips (horizontal scroll) */}
      <div style={{ display: "flex", gap: 6, overflowX: "auto", paddingBottom: 4 }}>
        {["all", "sre", "platform", "cloud"].map(p => (
          <ChipToggle key={p} label={p === "all" ? "All courses" : `${p.charAt(0).toUpperCase()+p.slice(1)} path`} active={pathFilter === p} onClick={() => setPathFilter(p)} />
        ))}
      </div>

      {cols.map((courses, ci) => (
        <div key={ci}>
          <div style={{ fontFamily: "var(--font-mono)", fontWeight: 500, fontSize: 11, letterSpacing: "0.06em", textTransform: "uppercase", color: "var(--ont-ink-3)", marginBottom: 8 }}>
            Step {ci + 1}
          </div>
          {courses.map((course, i) => {
            const status = statusMap[course.id] ?? "later"
            const done = doneMap[course.id] ?? 0
            const total = totalMap[course.id] ?? 0
            const pct = total > 0 ? Math.round(done / total * 100) : 0
            const isExp = expanded === course.id
            const filtered = pathFilter !== "all" // simplified filter
            const buildsOn = course.needs.map(id => COURSES.find(c => c.id === id)).filter(Boolean) as MapCourse[]

            return (
              <div key={course.id} style={{ opacity: filtered ? 0.45 : 1 }}>
                <button
                  type="button"
                  onClick={() => setExpanded(isExp ? null : course.id)}
                  style={{
                    width: "100%", minHeight: 52, padding: "8px 0",
                    display: "flex", alignItems: "center", gap: 10,
                    background: "none", border: "none",
                    borderTop: i === 0 ? "none" : "1px solid var(--ont-rule)",
                    cursor: "pointer", textAlign: "left",
                  }}
                >
                  <span style={{ width: 12, height: 12, borderRadius: 3, flexShrink: 0, ...swatchStyle(status) }} />
                  <span style={{ fontFamily: "var(--font-mono)", fontWeight: 600, fontSize: 12, color: "var(--ont-ink-2)", flexShrink: 0 }}>{course.id}</span>
                  <span style={{ fontFamily: "var(--font-text)", fontWeight: 500, fontSize: 15, flex: 1, minWidth: 0 }}>{course.short}</span>
                  <span style={{ fontFamily: "var(--font-mono)", fontSize: 12, color: "var(--ont-ink-2)", flexShrink: 0 }}>{total > 0 ? `${pct}%` : "–"}</span>
                </button>
                {!isExp && buildsOn.length > 0 && (
                  <div style={{ fontFamily: "var(--font-text)", fontSize: 13, color: "var(--ont-ink-2)", paddingBottom: 8, paddingLeft: 22 }}>
                    Builds on: {buildsOn.map(c => `${c.id} ${(doneMap[c.id] ?? 0) > 0 ? "✓" : ""}`).join(", ")}
                  </div>
                )}
                {isExp && (
                  <div style={{ paddingLeft: 22, paddingBottom: 12 }}>
                    {buildsOn.length > 0 && (
                      <div style={{ fontFamily: "var(--font-text)", fontSize: 13, color: "var(--ont-ink-2)", marginBottom: 6 }}>
                        Builds on: {buildsOn.map(c => `${c.id} ${c.short} ${(doneMap[c.id] ?? 0) > 0 ? "✓" : ""}`).join(" · ")}
                      </div>
                    )}
                    <a
                      href={`/courses/${course.id.toLowerCase()}/`}
                      style={{ fontFamily: "var(--font-text)", fontSize: 14, color: "var(--ont-accent)", textDecoration: "underline" }}
                    >
                      Open course →
                    </a>
                  </div>
                )}
              </div>
            )
          })}
        </div>
      ))}
    </div>
  )
}

const CARD_STYLE: React.CSSProperties = {
  background: "var(--ont-surface)",
  border: "1px solid var(--ont-rule)",
  borderRadius: 8,
  padding: 20,
  display: "flex",
  flexDirection: "column",
  gap: 16,
  minWidth: 0,
}

const INSET_STYLE: React.CSSProperties = {
  background: "var(--ont-bg)",
  border: "1px solid var(--ont-rule)",
  borderRadius: 6,
  padding: 16,
}

const LABEL_STYLE: React.CSSProperties = {
  fontFamily: "var(--font-mono)",
  fontWeight: 500,
  fontSize: 11,
  letterSpacing: "0.06em",
  textTransform: "uppercase" as const,
  color: "var(--ont-ink-3)",
}
