"use client"

import * as React from "react"
import {
  useEngageStore,
  buildHeatWeeks,
  buildSteadyWeeks,
  heatLevel,
  mondayOf,
  localISO,
  MON,
  DAY,
  fmtDM,
  isActive,
  type HeatDay,
  type HeatMetric,
  type WeekState,
} from "@/lib/progress-store"

// ── Segmented control ─────────────────────────────────────────────────

function SegmentedControl({ options, value, onChange }: {
  options: { value: string; label: string }[]
  value: string
  onChange: (v: string) => void
}) {
  const ref = React.useRef<HTMLDivElement>(null)
  return (
    <div
      ref={ref}
      role="radiogroup"
      style={{
        display: "flex",
        border: "1px solid var(--ont-rule)",
        borderRadius: 6,
        overflow: "hidden",
        flexShrink: 0,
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
                e.preventDefault()
                onChange(options[(i + 1) % options.length].value)
              } else if (e.key === "ArrowLeft" || e.key === "ArrowUp") {
                e.preventDefault()
                onChange(options[(i - 1 + options.length) % options.length].value)
              }
            }}
            style={{
              height: 32,
              padding: "0 12px",
              fontFamily: "var(--font-mono)",
              fontSize: 12.5,
              fontWeight: 500,
              whiteSpace: "nowrap",
              border: "none",
              borderLeft: i > 0 ? "1px solid var(--ont-rule)" : "none",
              cursor: "pointer",
              background: checked ? "var(--ont-ink)" : "transparent",
              color: checked ? "var(--ont-bg)" : "var(--ont-ink-2)",
              transition: "background 0.1s, color 0.1s",
            }}
          >
            {opt.label}
          </button>
        )
      })}
    </div>
  )
}

// ── HeatCell ──────────────────────────────────────────────────────────

function HeatCell({ day, level, isFuture, onFocus, onBlur, isToday, tabIndex }: {
  day: HeatDay
  level: 0|1|2|3|4
  isFuture: boolean
  onFocus: (day: HeatDay) => void
  onBlur: () => void
  isToday: boolean
  tabIndex: number
}) {
  if (isFuture) {
    return <div style={{ width: 13, height: 13, borderRadius: 2, visibility: "hidden" }} />
  }
  const label = `${DAY[day.date.getDay() === 0 ? 6 : day.date.getDay()-1]} ${fmtDM(day.date)}: ${day.m} minutes, ${day.l} lessons, ${day.r} recalls`
  return (
    <button
      type="button"
      tabIndex={tabIndex}
      aria-label={label}
      onMouseEnter={() => onFocus(day)}
      onMouseLeave={onBlur}
      onFocus={() => onFocus(day)}
      onBlur={onBlur}
      style={{
        width: 13,
        height: 13,
        borderRadius: 2,
        border: "none",
        padding: 0,
        cursor: "pointer",
        background: `var(--heat-${level})`,
        outline: isToday ? "1.5px solid var(--ont-ink)" : "none",
        outlineOffset: 1,
        flexShrink: 0,
      }}
    />
  )
}

// ── Main component ────────────────────────────────────────────────────

export function StudyLog() {
  const store = useEngageStore()
  const [metric, setMetric] = React.useState<HeatMetric>("min")
  const [hovered, setHovered] = React.useState<HeatDay | null>(null)
  const scrollRef = React.useRef<HTMLDivElement>(null)

  const today = React.useMemo(() => new Date(), [])
  const todayISO = localISO(today)
  const weeks = React.useMemo(() => buildHeatWeeks(store.log, today), [store.log, today])
  const { states, run, restWeekDate } = React.useMemo(() => buildSteadyWeeks(store.log, today), [store.log, today])

  const hasData = Object.keys(store.log).length > 0
  const storageOk = typeof window !== "undefined"

  // Scroll newest week into view on mount
  React.useEffect(() => {
    if (scrollRef.current) {
      scrollRef.current.scrollLeft = scrollRef.current.scrollWidth
    }
  }, [])

  // Active days + total hours in window
  const { activeDays, totalMin } = React.useMemo(() => {
    let activeDays = 0, totalMin = 0
    for (const week of weeks) {
      for (const day of week) {
        if (!day) continue
        if (isActive(day)) activeDays++
        totalMin += day.m
      }
    }
    return { activeDays, totalMin }
  }, [weeks])

  const defaultReadout = hasData
    ? `${activeDays} study days · ${Math.round(totalMin/60)} h in 26 weeks`
    : "No study logged yet — open any lesson and it starts counting."

  const readout = hovered
    ? (() => {
        const dow = DAY[hovered.date.getDay() === 0 ? 6 : hovered.date.getDay()-1]
        return `${dow} ${fmtDM(hovered.date)} · ${hovered.m} min · ${hovered.l} lessons · ${hovered.r} recalls`
      })()
    : defaultReadout

  // Month labels: one per week column, show month name only for weeks whose Monday is day 1–7
  const monthLabels = weeks.map(week => {
    const mon = week[0]?.date
    if (!mon) return ""
    return mon.getDate() <= 7 ? MON[mon.getMonth()] : ""
  })

  if (!storageOk) {
    return (
      <div style={CARD_STYLE}>
        <p style={{ fontFamily: "var(--font-mono)", fontSize: 11, letterSpacing: "0.06em", textTransform: "uppercase", color: "var(--ont-ink-3)", margin: 0 }}>
          Study log unavailable
        </p>
        <p style={{ fontFamily: "var(--font-text)", fontSize: 13.5, color: "var(--ont-ink-2)", margin: 0 }}>
          This browser is blocking local storage, so progress can't be saved here.
        </p>
      </div>
    )
  }

  const metricOpts = [
    { value: "min", label: "Minutes" },
    { value: "les", label: "Lessons" },
    { value: "rec", label: "Recall" },
  ]

  return (
    <div style={CARD_STYLE}>
      {/* Header */}
      <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", flexWrap: "wrap", gap: 10 }}>
        <span style={{ fontFamily: "var(--font-serif)", fontWeight: 600, fontSize: 17 }}>Study log · 26 weeks</span>
        <SegmentedControl options={metricOpts} value={metric} onChange={v => setMetric(v as HeatMetric)} />
      </div>

      {/* Heatmap scroller */}
      <div
        ref={scrollRef}
        style={{ overflowX: "auto", paddingBottom: 4 }}
        onMouseLeave={() => setHovered(null)}
      >
        <div style={{ display: "grid", gridTemplateColumns: "28px auto", gap: 4, width: "max-content" }}>
          {/* Row 1: empty + month labels */}
          <div />
          <div style={{ display: "flex", gap: 3, height: 14 }}>
            {monthLabels.map((label, i) => (
              <div key={i} style={{ width: 13, fontSize: 10.5, fontFamily: "var(--font-mono)", color: "var(--ont-ink-3)", overflow: "visible", whiteSpace: "nowrap" }}>
                {label}
              </div>
            ))}
          </div>

          {/* Row 2: weekday labels + grid */}
          <div style={{ display: "grid", gridTemplateRows: "repeat(7,13px)", gap: 3, alignContent: "start" }}>
            {["Mon","","Wed","","Fri","","Sun"].map((d,i) => (
              <div key={i} style={{ fontSize: 10.5, fontFamily: "var(--font-mono)", color: "var(--ont-ink-3)", lineHeight: "13px", height: 13 }}>
                {d}
              </div>
            ))}
          </div>

          {/* Week columns */}
          <div style={{ display: "flex", gap: 3 }}>
            {weeks.map((week, wi) => (
              <div key={wi} style={{ display: "grid", gridTemplateRows: "repeat(7,13px)", gap: 3 }}>
                {week.map((day, di) => {
                  if (!day) {
                    // future day placeholder
                    return <div key={di} style={{ width: 13, height: 13, borderRadius: 2, visibility: "hidden" }} />
                  }
                  const v = metric === "min" ? day.m : metric === "les" ? day.l : day.r
                  const level = hasData ? heatLevel(v, metric) : 0
                  const isToday = day.iso === todayISO
                  return (
                    <HeatCell
                      key={di}
                      day={day}
                      level={level}
                      isFuture={false}
                      isToday={isToday}
                      tabIndex={isToday ? 0 : -1}
                      onFocus={setHovered}
                      onBlur={() => setHovered(null)}
                    />
                  )
                })}
              </div>
            ))}
          </div>
        </div>
      </div>

      {/* Footer: readout + legend */}
      <div style={{ display: "flex", justifyContent: "space-between", flexWrap: "wrap", gap: 10 }}>
        <span
          aria-live="polite"
          style={{ fontFamily: "var(--font-mono)", fontSize: 12.5, color: hovered ? "var(--ont-ink)" : "var(--ont-ink-2)" }}
        >
          {readout}
        </span>
        <div style={{ display: "flex", alignItems: "center", gap: 4, fontFamily: "var(--font-mono)", fontSize: 12, color: "var(--ont-ink-2)" }}>
          <span>Less</span>
          {([0,1,2,3,4] as const).map(l => (
            <div key={l} style={{ width: 11, height: 11, borderRadius: 2, background: `var(--heat-${l})` }} />
          ))}
          <span>More</span>
        </div>
      </div>

      {/* SteadyWeeks */}
      <div style={{ borderTop: "1px dashed var(--ont-rule)", paddingTop: 14 }}>
        <div style={{ display: "grid", gridTemplateColumns: "auto minmax(0,1fr)", gap: "10px 20px", alignItems: "center" }}>
          {/* Left: big number */}
          <div>
            <div style={{ fontFamily: "var(--font-serif)", fontWeight: 600, fontSize: 34, lineHeight: 1 }}>
              {hasData ? run : "–"}
            </div>
            <div style={{ fontFamily: "var(--font-mono)", fontSize: 11, fontWeight: 500, letterSpacing: "0.06em", textTransform: "uppercase", color: "var(--ont-ink-3)", marginTop: 2 }}>
              steady weeks
            </div>
          </div>

          {/* Right: week strip + explainer */}
          <div style={{ display: "flex", flexDirection: "column", gap: 8 }}>
            <WeekStrip states={states.slice(-14)} startWeek={states.length - 14} startDate={(() => {
              const mon = mondayOf(today)
              mon.setDate(mon.getDate() - 14*7)
              return mon
            })()} />
            <p style={{ fontFamily: "var(--font-text)", fontSize: 13, color: "var(--ont-ink-2)", margin: 0 }}>
              A steady week is 3+ study days. One rest week every 4 weeks keeps the run going.
              {restWeekDate && states.slice(-14).includes("rest") && (
                <> — the gap in week of {fmtDM(restWeekDate)} used one.</>
              )}
            </p>
          </div>
        </div>
      </div>
    </div>
  )
}

function WeekStrip({ states, startDate }: { states: WeekState[]; startWeek: number; startDate: Date }) {
  return (
    <div style={{ display: "flex", gap: 4, flexWrap: "wrap" }}>
      {states.map((st, i) => {
        const weekMon = new Date(startDate)
        weekMon.setDate(startDate.getDate() + i*7)
        const label = `Week of ${fmtDM(weekMon)}: ${st}`
        return (
          <div
            key={i}
            title={label}
            aria-label={label}
            style={{
              width: 18,
              height: 18,
              borderRadius: 3,
              display: "flex",
              alignItems: "center",
              justifyContent: "center",
              fontFamily: "var(--font-mono)",
              fontWeight: 600,
              fontSize: 10,
              ...(st === "steady"
                ? { background: "var(--ont-ok)", border: "1.5px solid var(--ont-ok)", color: "var(--ont-ok-ink)" }
                : st === "rest"
                ? { background: "var(--ont-ok-soft)", border: "1.5px solid var(--ont-ok)", color: "var(--ont-ok)" }
                : { background: "transparent", border: "1.5px dashed var(--ont-ink-3)", color: "transparent" }),
            }}
          >
            {st === "rest" ? "R" : ""}
          </div>
        )
      })}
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
