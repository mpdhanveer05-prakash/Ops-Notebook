"use client"

import * as React from "react"
import {
  useEngageStore,
  savePlan,
  localISO,
  mondayOf,
  fmtDM,
  isActive,
  MON,
  DAY,
  computeFinishDate,
  fmtFinishDate,
  type WeekPlan,
} from "@/lib/progress-store"

// ── Helpers ───────────────────────────────────────────────────────────

function fmtHours(min: number): string {
  const h = +(min / 60).toFixed(2)
  return `${h} h`
}

function weekRange(mon: Date): string {
  const sun = new Date(mon); sun.setDate(mon.getDate() + 6)
  if (mon.getMonth() === sun.getMonth()) {
    return `${mon.getDate()}–${sun.getDate()} ${MON[mon.getMonth()]}`
  }
  return `${mon.getDate()} ${MON[mon.getMonth()]}–${sun.getDate()} ${MON[sun.getMonth()]}`
}

function isoDate(d: Date): string {
  return `${d.getFullYear()}-${String(d.getMonth()+1).padStart(2,'0')}-${String(d.getDate()).padStart(2,'0')}`
}

// ── DayToggle ─────────────────────────────────────────────────────────

type DayState = "done" | "planned-upcoming" | "planned-moved" | "rest"

function DayToggle({ dayIdx, dayName, isPlanned, today, date, isDone, onToggle }: {
  dayIdx: number
  dayName: string
  isPlanned: boolean
  today: Date
  date: Date
  isDone: boolean
  onToggle: () => void
}) {
  const isToday = isoDate(date) === isoDate(today)
  const isPast = date < today && !isToday
  const isUpcoming = date > today || (isToday && !isDone)

  let state: DayState
  if (isDone) state = "done"
  else if (isPlanned && isPast && !isDone) state = "planned-moved"
  else if (isPlanned && (isUpcoming || isToday)) state = "planned-upcoming"
  else state = "rest"

  const styles = dayToggleStyle(state, isToday)
  const glyph = state === "done" ? "✓" : (isPlanned ? "●" : "○")
  const label = `${DAY[dayIdx]}, ${state === "done" ? "studied" : isPlanned ? "planned day" : "rest day"}`

  return (
    <button
      type="button"
      aria-pressed={isPlanned}
      aria-label={label}
      onClick={onToggle}
      style={{
        minHeight: 56,
        borderRadius: 6,
        display: "flex",
        flexDirection: "column",
        alignItems: "center",
        justifyContent: "center",
        gap: 2,
        cursor: "pointer",
        padding: "6px 4px",
        ...styles,
      }}
    >
      <span style={{ fontFamily: "var(--font-mono)", fontWeight: 500, fontSize: 12 }}>{dayName}</span>
      <span style={{ fontFamily: "var(--font-mono)", fontWeight: 600, fontSize: 13 }}>{glyph}</span>
    </button>
  )
}

function dayToggleStyle(state: DayState, isToday: boolean): React.CSSProperties {
  if (state === "done") {
    return { background: "var(--ont-ok)", border: "1.5px solid var(--ont-ok)", color: "var(--ont-ok-ink)" }
  }
  if (state === "planned-moved") {
    return {
      background: isToday ? "var(--ont-accent-soft)" : "var(--ont-raised)",
      border: "1.5px dashed var(--ont-accent)",
      color: "var(--ont-ink)",
    }
  }
  if (state === "planned-upcoming") {
    return {
      background: isToday ? "var(--ont-accent-soft)" : "var(--ont-raised)",
      border: "1.5px solid var(--ont-ink)",
      color: "var(--ont-ink)",
    }
  }
  // rest
  return {
    background: isToday ? "var(--ont-accent-soft)" : "var(--ont-raised)",
    border: "1px solid var(--ont-rule)",
    color: "var(--ont-ink-3)",
  }
}

// ── SegmentedControl (local, 4-option) ────────────────────────────────

function SegmentedControl({ options, value, onChange }: {
  options: { value: string; label: string }[]
  value: string
  onChange: (v: string) => void
}) {
  return (
    <div
      role="radiogroup"
      style={{
        display: "flex",
        border: "1px solid var(--ont-rule)",
        borderRadius: 6,
        overflow: "hidden",
        alignSelf: "flex-start",
      }}
    >
      {options.map((opt, i) => {
        const checked = opt.value === value
        return (
          <button
            key={opt.value}
            type="button"
            role="radio"
            aria-checked={checked}
            tabIndex={checked ? 0 : -1}
            onClick={() => onChange(opt.value)}
            onKeyDown={(e) => {
              if (e.key === "ArrowRight" || e.key === "ArrowDown") {
                e.preventDefault(); onChange(options[(i + 1) % options.length].value)
              } else if (e.key === "ArrowLeft" || e.key === "ArrowUp") {
                e.preventDefault(); onChange(options[(i - 1 + options.length) % options.length].value)
              }
            }}
            style={{
              height: 32, padding: "0 12px",
              fontFamily: "var(--font-mono)", fontSize: 12.5, fontWeight: 500,
              whiteSpace: "nowrap", border: "none",
              borderLeft: i > 0 ? "1px solid var(--ont-rule)" : "none",
              cursor: "pointer",
              background: checked ? "var(--ont-ink)" : "transparent",
              color: checked ? "var(--ont-bg)" : "var(--ont-ink-2)",
            }}
          >
            {opt.label}
          </button>
        )
      })}
    </div>
  )
}

// ── PlanSetupSheet ────────────────────────────────────────────────────

function PlanSetupSheet({ onClose, initialPlan }: {
  onClose: () => void
  initialPlan: WeekPlan | null
}) {
  const DEFAULT_DAYS: [0|1,0|1,0|1,0|1,0|1,0|1,0|1] = [1,1,0,1,0,1,0]
  const [days, setDays] = React.useState<[0|1,0|1,0|1,0|1,0|1,0|1,0|1]>(
    initialPlan?.days ?? DEFAULT_DAYS
  )
  const [min, setMin] = React.useState<15|30|45|60>(initialPlan?.min ?? 45)
  const panelRef = React.useRef<HTMLDivElement>(null)
  const triggerRef = React.useRef<HTMLButtonElement | null>(null)

  // Trap focus
  React.useEffect(() => {
    const prev = document.activeElement as HTMLElement
    panelRef.current?.focus()
    return () => { prev?.focus() }
  }, [])

  React.useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if (e.key === "Escape") onClose()
    }
    window.addEventListener("keydown", onKey)
    return () => window.removeEventListener("keydown", onKey)
  }, [onClose])

  function toggleDay(i: number) {
    setDays(d => {
      const next = [...d] as typeof days
      next[i] = next[i] ? 0 : 1
      return next
    })
  }

  function save() {
    const weekly = days.reduce<number>((s, v) => s + v, 0) * min
    if (weekly === 0) return // must pick at least one day
    savePlan({ days, min, path: "", since: localISO() })
    onClose()
  }

  const weekly = days.reduce<number>((s, v) => s + v, 0) * min
  const today = new Date()
  const finishDate = weekly > 0 ? computeFinishDate(1200, weekly, today) : null

  return (
    <div
      style={{
        position: "fixed", inset: 0, zIndex: 100,
        background: "rgba(0,0,0,0.5)",
        display: "flex", alignItems: "center", justifyContent: "center",
        padding: 20,
      }}
      onClick={(e) => { if (e.target === e.currentTarget) onClose() }}
    >
      <div
        ref={panelRef}
        role="dialog"
        aria-modal
        aria-label="Set up your weekly plan"
        tabIndex={-1}
        style={{
          background: "var(--ont-surface)",
          border: "1px solid var(--ont-rule)",
          borderRadius: 10,
          padding: 24,
          width: "100%",
          maxWidth: 520,
          display: "flex",
          flexDirection: "column",
          gap: 20,
          outline: "none",
        }}
      >
        <span style={{ fontFamily: "var(--font-serif)", fontWeight: 600, fontSize: 17 }}>Plan your week</span>

        {/* Day selection */}
        <div style={{ display: "flex", flexDirection: "column", gap: 8 }}>
          <span style={LABEL_STYLE}>Study days — tap to select</span>
          <div
            role="group"
            aria-label="Study days"
            style={{ display: "grid", gridTemplateColumns: "repeat(7,minmax(0,1fr))", gap: 6 }}
          >
            {DAY.map((name, i) => (
              <button
                key={i}
                type="button"
                aria-pressed={days[i] === 1}
                onClick={() => toggleDay(i)}
                style={{
                  minHeight: 56, borderRadius: 6,
                  display: "flex", flexDirection: "column",
                  alignItems: "center", justifyContent: "center", gap: 2,
                  cursor: "pointer", padding: "6px 4px",
                  ...(days[i]
                    ? { background: "var(--ont-raised)", border: "1.5px solid var(--ont-ink)", color: "var(--ont-ink)" }
                    : { background: "var(--ont-raised)", border: "1px solid var(--ont-rule)", color: "var(--ont-ink-3)" }
                  ),
                }}
              >
                <span style={{ fontFamily: "var(--font-mono)", fontWeight: 500, fontSize: 12 }}>{name}</span>
                <span style={{ fontFamily: "var(--font-mono)", fontWeight: 600, fontSize: 13 }}>{days[i] ? "●" : "○"}</span>
              </button>
            ))}
          </div>
        </div>

        {/* Session length */}
        <div style={{ display: "flex", flexDirection: "column", gap: 8 }}>
          <span style={LABEL_STYLE}>Session length</span>
          <SegmentedControl
            options={[{value:"15",label:"15 min"},{value:"30",label:"30 min"},{value:"45",label:"45 min"},{value:"60",label:"60 min"}]}
            value={String(min)}
            onChange={v => setMin(Number(v) as 15|30|45|60)}
          />
        </div>

        {/* Live forecast */}
        {weekly > 0 && finishDate && (
          <div style={INSET_STYLE}>
            <span style={{ fontFamily: "var(--font-mono)", fontSize: 12.5, color: "var(--ont-ink-2)" }}>
              {fmtHours(weekly)} per week · finish estimate: {fmtFinishDate(finishDate, today)}
            </span>
          </div>
        )}
        {weekly === 0 && (
          <p style={{ fontFamily: "var(--font-text)", fontSize: 13, color: "var(--ont-accent)", margin: 0 }}>
            Pick at least one day.
          </p>
        )}

        {/* Actions */}
        <div style={{ display: "flex", gap: 10, justifyContent: "flex-end" }}>
          <button
            type="button"
            onClick={onClose}
            style={{
              height: 40, padding: "0 16px", borderRadius: 6,
              border: "1.5px solid var(--ont-ink)", background: "transparent",
              fontFamily: "var(--font-text)", fontSize: 14, fontWeight: 600,
              color: "var(--ont-ink)", cursor: "pointer",
            }}
          >
            Back
          </button>
          <button
            type="button"
            onClick={save}
            disabled={weekly === 0}
            style={{
              height: 40, padding: "0 16px", borderRadius: 6,
              border: "none",
              background: weekly === 0 ? "var(--ont-rule)" : "var(--ont-accent)",
              fontFamily: "var(--font-text)", fontSize: 14, fontWeight: 600,
              color: weekly === 0 ? "var(--ont-ink-3)" : "var(--ont-accent-ink)",
              cursor: weekly === 0 ? "not-allowed" : "pointer",
            }}
          >
            Save plan
          </button>
        </div>
      </div>
    </div>
  )
}

// ── Main component ────────────────────────────────────────────────────

export function WeeklyPlan({ remainingMin = 1200 }: { remainingMin?: number }) {
  const store = useEngageStore()
  const { plan, log } = store
  const [showSheet, setShowSheet] = React.useState(false)
  const today = React.useMemo(() => new Date(), [])
  const mon = React.useMemo(() => mondayOf(today), [today])

  const storageOk = typeof window !== "undefined"

  // Current week days (Mon=0…Sun=6)
  const weekDays = React.useMemo(() =>
    Array.from({ length: 7 }, (_, i) => {
      const d = new Date(mon); d.setDate(mon.getDate() + i); return d
    }), [mon])

  function toggleDay(i: number) {
    if (!plan) return
    const days = [...plan.days] as typeof plan.days
    days[i] = days[i] ? 0 : 1
    savePlan({ ...plan, days })
  }

  function changeLength(v: string) {
    if (!plan) return
    savePlan({ ...plan, min: Number(v) as 15|30|45|60 })
  }

  // Forecast
  const weekly = plan ? plan.days.reduce<number>((s, v) => s + v, 0) * plan.min : 0
  const finishDate = weekly > 0 && remainingMin > 0 ? computeFinishDate(remainingMin, weekly, today) : null

  // Missed / moved time note
  const movedNote = React.useMemo(() => {
    if (!plan) return ""
    let missedMin = 0
    let firstFreeAhead = ""
    for (let i = 0; i < 7; i++) {
      const d = weekDays[i]
      const isPast = d < today && isoDate(d) !== isoDate(today)
      const isPlanned = plan.days[i] === 1
      if (isPlanned && isPast && !isActive(log[isoDate(d)])) {
        missedMin += plan.min
      }
      if (!firstFreeAhead && d > today && plan.days[i] === 0) {
        firstFreeAhead = DAY[i]
      }
    }
    if (missedMin === 0) return ""
    if (firstFreeAhead) return `${missedMin} min from earlier moves to ${firstFreeAhead}. `
    return "This week's missed time pushes the date back. "
  }, [plan, log, weekDays, today])

  if (!storageOk) {
    return (
      <div style={CARD_STYLE}>
        <p style={LABEL_STYLE}>Weekly plan unavailable</p>
        <p style={{ fontFamily: "var(--font-text)", fontSize: 13.5, color: "var(--ont-ink-2)", margin: 0 }}>
          This browser is blocking local storage, so plans can&apos;t be saved here.
        </p>
      </div>
    )
  }

  // Empty state
  if (!plan) {
    return (
      <>
        <div style={{ ...CARD_STYLE, gap: 18 }}>
          <div style={{ display: "flex", justifyContent: "space-between", alignItems: "baseline", flexWrap: "wrap", gap: 8 }}>
            <span style={{ fontFamily: "var(--font-serif)", fontWeight: 600, fontSize: 17 }}>
              This week · {weekRange(mon)}
            </span>
          </div>
          <div style={{ display: "flex", flexDirection: "column", gap: 8 }}>
            <span style={LABEL_STYLE}>No plan yet</span>
            <p style={{ fontFamily: "var(--font-text)", fontSize: 13.5, color: "var(--ont-ink-2)", margin: 0 }}>
              Pick your days and session length to get a finish date for your stage.
            </p>
          </div>
          <button
            type="button"
            onClick={() => setShowSheet(true)}
            style={{
              height: 40, padding: "0 16px", borderRadius: 6, border: "none", alignSelf: "flex-start",
              background: "var(--ont-accent)", color: "var(--ont-accent-ink)",
              fontFamily: "var(--font-text)", fontWeight: 600, fontSize: 14, cursor: "pointer",
            }}
          >
            Plan my week
          </button>
        </div>
        {showSheet && <PlanSetupSheet onClose={() => setShowSheet(false)} initialPlan={null} />}
      </>
    )
  }

  return (
    <>
      <div style={{ ...CARD_STYLE, gap: 18 }}>
        {/* Header */}
        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "baseline", flexWrap: "wrap", gap: 8 }}>
          <span style={{ fontFamily: "var(--font-serif)", fontWeight: 600, fontSize: 17 }}>
            This week · {weekRange(mon)}
          </span>
          <button
            type="button"
            onClick={() => setShowSheet(true)}
            style={{
              fontFamily: "var(--font-mono)", fontSize: 12, color: "var(--ont-ink-2)",
              background: "none", border: "none", cursor: "pointer", textDecoration: "underline",
            }}
          >
            Edit plan
          </button>
        </div>

        {/* PlanDays */}
        <div style={{ display: "flex", flexDirection: "column", gap: 8 }}>
          <span style={LABEL_STYLE}>Study days — tap to change</span>
          <div
            role="group"
            aria-label="Study days"
            style={{ display: "grid", gridTemplateColumns: "repeat(7,minmax(0,1fr))", gap: 6 }}
          >
            {weekDays.map((date, i) => (
              <DayToggle
                key={i}
                dayIdx={i}
                dayName={DAY[i]}
                isPlanned={plan.days[i] === 1}
                today={today}
                date={date}
                isDone={isActive(log[isoDate(date)])}
                onToggle={() => toggleDay(i)}
              />
            ))}
          </div>
          <span style={{ fontFamily: "var(--font-mono)", fontSize: 12, color: "var(--ont-ink-3)" }}>
            ✓ done · ● planned · ○ rest · today is {DAY[(today.getDay()+6)%7]}
          </span>
        </div>

        {/* SessionLength */}
        <div style={{ display: "flex", flexDirection: "column", gap: 8 }}>
          <span style={LABEL_STYLE}>Session length</span>
          <SegmentedControl
            options={[{value:"15",label:"15 min"},{value:"30",label:"30 min"},{value:"45",label:"45 min"},{value:"60",label:"60 min"}]}
            value={String(plan.min)}
            onChange={changeLength}
          />
        </div>

        {/* PlanForecast */}
        <div
          aria-live="polite"
          style={{ ...INSET_STYLE, display: "grid", gridTemplateColumns: "repeat(auto-fit,minmax(140px,1fr))", gap: 12 }}
        >
          <div>
            <div style={LABEL_STYLE}>Per week</div>
            <div style={{ fontFamily: "var(--font-serif)", fontWeight: 600, fontSize: 26, lineHeight: 1.1, marginTop: 4 }}>
              {weekly > 0 ? fmtHours(weekly) : "–"}
            </div>
          </div>
          <div>
            <div style={LABEL_STYLE}>Done by</div>
            <div style={{
              fontFamily: "var(--font-serif)", fontWeight: 600, fontSize: 26, lineHeight: 1.1, marginTop: 4,
              color: remainingMin === 0 ? "var(--ont-ok)" : "var(--ont-accent)",
            }}>
              {remainingMin === 0 ? "Done" : weekly === 0 ? "—" : finishDate ? fmtFinishDate(finishDate, today) : "—"}
            </div>
          </div>
          <div style={{ gridColumn: "1/-1" }}>
            <p style={{ fontFamily: "var(--font-text)", fontSize: 13.5, color: "var(--ont-ink-2)", margin: 0, lineHeight: 1.55 }}>
              {remainingMin === 0
                ? "Stage complete — the next stage starts on your next planned day."
                : weekly === 0
                ? "Pick at least one day."
                : `${movedNote}${fmtHours(remainingMin)} left in this stage. Miss a planned day and its time moves to your next free day — the date only slips if the week runs out.`
              }
            </p>
          </div>
        </div>
      </div>
      {showSheet && <PlanSetupSheet onClose={() => setShowSheet(false)} initialPlan={plan} />}
    </>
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
  textTransform: "uppercase",
  color: "var(--ont-ink-3)",
}
