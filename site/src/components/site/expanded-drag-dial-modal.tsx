"use client"

import * as React from "react"
import { useDragDial, MAX_DIAL_MS } from "@/contexts/drag-dial-context"
import { useSettings } from "@/lib/settings"

function fmtTime(ms: number): string {
  if (ms <= 0) return "0:00"
  const totalSec = Math.ceil(ms / 1000)
  const m = Math.floor(totalSec / 60)
  const s = totalSec % 60
  return `${m}:${s.toString().padStart(2, "0")}`
}

function getTokens(isDark: boolean) {
  return isDark
    ? { cardBg: "#1F1E1B", face: "#2A2825", border: "#3A3732", btnBorder: "#4A463F", ink: "#F3EFE7", muted: "#A39E94", tickMinor: "#5A564F", accent: "#E2552B", onInk: "#1C1B19", hubShadow: "0 2px 8px rgba(0,0,0,.55)" }
    : { cardBg: "#F8F5EF", face: "#EFEAE2", border: "#D9D3C8", btnBorder: "#CFC8BB", ink: "#1C1B19", muted: "#6E6A62", tickMinor: "#BDB5A7", accent: "#E2552B", onInk: "#F8F5EF", hubShadow: "0 2px 8px rgba(28,27,25,.25)" }
}

const DIAL = 280
const CX = DIAL / 2
const CY = DIAL / 2
const TRACK_R = 118
const ARC_R = 108
const HUB_R = 56

function DialTicks({ tok }: { tok: ReturnType<typeof getTokens> }) {
  return (
    <>
      {Array.from({ length: 60 }, (_, i) => {
        const isMajor = i % 5 === 0
        const angle = (i / 60) * 2 * Math.PI - Math.PI / 2
        const r1 = TRACK_R - (isMajor ? 10 : 5)
        const x1 = CX + r1 * Math.cos(angle)
        const y1 = CY + r1 * Math.sin(angle)
        const x2 = CX + TRACK_R * Math.cos(angle)
        const y2 = CY + TRACK_R * Math.sin(angle)
        return (
          <line key={i} x1={x1} y1={y1} x2={x2} y2={y2}
            stroke={isMajor ? tok.muted : tok.tickMinor}
            strokeWidth={isMajor ? 1.5 : 0.75}
            strokeLinecap="round"
          />
        )
      })}
    </>
  )
}

function MinuteLabels({ tok }: { tok: ReturnType<typeof getTokens> }) {
  const labels = [
    { min: 15, label: "15" },
    { min: 30, label: "30" },
    { min: 45, label: "45" },
  ]
  return (
    <>
      {labels.map(({ min, label }) => {
        const angle = (min / 60) * 2 * Math.PI - Math.PI / 2
        const r = TRACK_R - 20
        const x = CX + r * Math.cos(angle)
        const y = CY + r * Math.sin(angle)
        return (
          <text key={min} x={x} y={y + 4}
            textAnchor="middle"
            fontSize="10"
            fill={tok.muted}
            fontFamily="var(--font-dm-mono, var(--font-mono))"
            fontWeight="500"
          >
            {label}
          </text>
        )
      })}
    </>
  )
}

export function ExpandedDragDialModal() {
  const { totalMs, remainMs, status, isExpanded, setDuration, start, pause, reset, setExpanded } = useDragDial()
  const { theme } = useSettings()
  const isDark = theme === "night"
  const tok = getTokens(isDark)

  const canDrag = status === "idle"
  const isRunning = status === "running"
  const isDone = status === "done"

  // Progress arc (shows remainMs as proportion of MAX_DIAL_MS for consistent scale)
  const progress = totalMs > 0 ? Math.max(0, remainMs / totalMs) : 0
  const setProgress = totalMs / MAX_DIAL_MS
  const totalDash = 2 * Math.PI * ARC_R
  // When idle: show full setProgress arc. When running/paused/done: show progress arc
  const arcFraction = status === "idle" ? setProgress : (progress * setProgress)
  const progressDash = totalDash * arcFraction

  // Drag handle position: at the tip of the set-duration arc (idle/paused only)
  const handleAngle = setProgress * 2 * Math.PI - Math.PI / 2
  const handleX = CX + ARC_R * Math.cos(handleAngle)
  const handleY = CY + ARC_R * Math.sin(handleAngle)
  const showHandle = canDrag && totalMs > 0

  // Drag logic
  function handlePointerEvent(e: React.PointerEvent<SVGSVGElement>) {
    if (!canDrag) return
    if (e.type === "pointerdown") e.currentTarget.setPointerCapture(e.pointerId)
    if (e.type === "pointerdown" || (e.type === "pointermove" && e.buttons !== 0)) {
      const rect = e.currentTarget.getBoundingClientRect()
      const x = e.clientX - rect.left - CX
      const y = e.clientY - rect.top - CY
      let angle = Math.atan2(x, -y) * (180 / Math.PI)
      if (angle < 0) angle += 360
      const ms = Math.round((angle / 360) * MAX_DIAL_MS)
      setDuration(Math.max(60_000, ms)) // minimum 1 minute
    }
  }

  // Keyboard dismiss
  React.useEffect(() => {
    if (!isExpanded) return
    function onKey(e: KeyboardEvent) {
      if (e.key === "Escape") setExpanded(false)
    }
    window.addEventListener("keydown", onKey)
    return () => window.removeEventListener("keydown", onKey)
  }, [isExpanded, setExpanded])

  if (!isExpanded) return null

  return (
    <>
      {/* Backdrop */}
      <div
        role="presentation"
        onClick={() => setExpanded(false)}
        style={{
          position: "fixed", inset: 0, zIndex: 100,
          background: "rgba(0,0,0,0.42)",
          backdropFilter: "blur(2px)",
        }}
      />

      {/* Modal card */}
      <div
        role="dialog"
        aria-modal="true"
        aria-label="Countdown timer"
        style={{
          position: "fixed",
          top: "50%", left: "50%",
          transform: "translate(-50%, -50%)",
          zIndex: 101,
          width: 400,
          maxWidth: "calc(100vw - 32px)",
          background: tok.cardBg,
          border: `1px solid ${tok.border}`,
          borderRadius: 16,
          padding: "24px 24px 20px",
          boxShadow: "0 24px 64px rgba(0,0,0,0.3)",
        }}
      >
        {/* Header row */}
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", marginBottom: 20 }}>
          <span style={{ fontFamily: "var(--font-bricolage, var(--font-text))", fontSize: 15, fontWeight: 600, color: tok.ink, letterSpacing: "-0.01em" }}>
            Countdown Timer
          </span>
          <button
            onClick={() => setExpanded(false)}
            aria-label="Close timer"
            style={{
              display: "flex", alignItems: "center", justifyContent: "center",
              width: 28, height: 28,
              background: "transparent",
              border: `1px solid ${tok.btnBorder}`,
              borderRadius: 6,
              cursor: "pointer",
              color: tok.muted,
              fontSize: 15,
              lineHeight: 1,
            }}
          >
            ×
          </button>
        </div>

        {/* Dial SVG */}
        <div style={{ display: "flex", justifyContent: "center" }}>
          <svg
            width={DIAL} height={DIAL}
            viewBox={`0 0 ${DIAL} ${DIAL}`}
            style={{
              cursor: canDrag ? "crosshair" : "default",
              userSelect: "none",
              touchAction: "none",
            }}
            onPointerDown={handlePointerEvent}
            onPointerMove={handlePointerEvent}
          >
            {/* Dial face */}
            <circle cx={CX} cy={CY} r={TRACK_R} fill={tok.face} />

            {/* Tick marks */}
            <DialTicks tok={tok} />

            {/* Minute labels */}
            <MinuteLabels tok={tok} />

            {/* Arc track background */}
            <circle cx={CX} cy={CY} r={ARC_R}
              fill="none"
              stroke={tok.border}
              strokeWidth="10"
            />

            {/* Progress arc */}
            {totalMs > 0 && (
              <circle cx={CX} cy={CY} r={ARC_R}
                fill="none"
                stroke={isDone ? tok.muted : tok.accent}
                strokeWidth="10"
                strokeDasharray={`${progressDash} ${totalDash}`}
                strokeLinecap="round"
                transform={`rotate(-90, ${CX}, ${CY})`}
              />
            )}

            {/* Drag handle */}
            {showHandle && (
              <>
                <circle cx={handleX} cy={handleY} r={10}
                  fill={tok.cardBg}
                  stroke={tok.accent}
                  strokeWidth="2.5"
                />
                <circle cx={handleX} cy={handleY} r={4} fill={tok.accent} />
              </>
            )}

            {/* Hub */}
            <circle cx={CX} cy={CY} r={HUB_R}
              fill={tok.cardBg}
              style={{ filter: `drop-shadow(${tok.hubShadow})` }}
            />

            {/* Hub time display */}
            <text x={CX} y={CY - 6}
              textAnchor="middle"
              fontSize={totalMs > 0 ? "28" : "18"}
              fontWeight="600"
              fontFamily="var(--font-dm-mono, var(--font-mono))"
              fill={isDone ? tok.muted : tok.ink}
              letterSpacing="-0.5"
            >
              {totalMs > 0 ? fmtTime(remainMs) : "—"}
            </text>

            {/* Hub status label */}
            <text x={CX} y={CY + 18}
              textAnchor="middle"
              fontSize="10"
              fontFamily="var(--font-text)"
              fill={tok.muted}
              letterSpacing="0.04em"
              style={{ textTransform: "uppercase" } as React.CSSProperties}
            >
              {status === "idle" && totalMs === 0 && "drag to set"}
              {status === "idle" && totalMs > 0 && "ready"}
              {status === "running" && "running"}
              {status === "paused" && "paused"}
              {status === "done" && "done"}
            </text>
          </svg>
        </div>

        {/* Controls */}
        <div style={{ display: "flex", alignItems: "center", justifyContent: "center", gap: 12, marginTop: 16 }}>
          {/* Reset */}
          <button
            onClick={reset}
            disabled={totalMs === 0 && status === "idle"}
            aria-label="Reset timer"
            style={{
              display: "flex", alignItems: "center", justifyContent: "center",
              width: 44, height: 44,
              background: "transparent",
              border: `1px solid ${tok.btnBorder}`,
              borderRadius: 10,
              cursor: totalMs === 0 && status === "idle" ? "not-allowed" : "pointer",
              color: totalMs === 0 && status === "idle" ? tok.muted : tok.ink,
              fontSize: 18,
              opacity: totalMs === 0 && status === "idle" ? 0.4 : 1,
              transition: "opacity 0.15s",
            }}
          >
            ↺
          </button>

          {/* Play / Pause */}
          <button
            onClick={isRunning ? pause : start}
            disabled={totalMs === 0 || isDone}
            aria-label={isRunning ? "Pause timer" : "Start timer"}
            style={{
              display: "flex", alignItems: "center", justifyContent: "center",
              width: 60, height: 60,
              background: totalMs === 0 || isDone ? tok.border : tok.accent,
              border: "none",
              borderRadius: 14,
              cursor: totalMs === 0 || isDone ? "not-allowed" : "pointer",
              color: tok.onInk,
              fontSize: 24,
              opacity: totalMs === 0 || isDone ? 0.5 : 1,
              transition: "opacity 0.15s, background 0.15s",
              boxShadow: totalMs > 0 && !isDone ? `0 4px 14px ${tok.accent}55` : "none",
            }}
          >
            {isRunning ? "⏸" : "▶"}
          </button>

          {/* Spacer to balance reset button */}
          <div style={{ width: 44 }} />
        </div>

        {/* Hint */}
        {status === "idle" && totalMs === 0 && (
          <p style={{
            margin: "14px 0 0",
            textAlign: "center",
            fontFamily: "var(--font-text)",
            fontSize: 12,
            color: tok.muted,
            lineHeight: 1.5,
          }}>
            Drag around the dial to set a duration
          </p>
        )}
      </div>
    </>
  )
}
