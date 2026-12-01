"use client"

import * as React from "react"
import { useDragDial } from "@/contexts/drag-dial-context"
import { useSettings } from "@/lib/settings"

function fmtCompact(ms: number): string {
  if (ms <= 0) return "0:00"
  const totalSec = Math.ceil(ms / 1000)
  const m = Math.floor(totalSec / 60)
  const s = totalSec % 60
  return `${m}:${s.toString().padStart(2, "0")}`
}

export function CompactDragDial() {
  const { totalMs, remainMs, status, isExpanded, setExpanded } = useDragDial()
  const { theme } = useSettings()
  const isDark = theme === "night"

  const accent = "#E2552B"
  const muted = isDark ? "#A39E94" : "#6E6A62"
  const ink = isDark ? "#F3EFE7" : "#1C1B19"
  const trackColor = isDark ? "#3A3732" : "#D9D3C8"

  const hasTimer = totalMs > 0
  const progress = hasTimer ? Math.max(0, Math.min(1, remainMs / totalMs)) : 0

  const SIZE = 36
  const R = 13
  const C = 2 * Math.PI * R
  const progressDash = C * progress

  const isRunning = status === "running"
  const isDone = status === "done"

  return (
    <button
      onClick={() => setExpanded(!isExpanded)}
      aria-label={hasTimer ? `Timer: ${fmtCompact(remainMs)} — click to open` : "Open countdown timer"}
      aria-pressed={isExpanded}
      style={{
        display: "flex",
        flexDirection: "column",
        alignItems: "center",
        justifyContent: "center",
        gap: 2,
        background: isExpanded ? (isDark ? "rgba(226,85,43,0.12)" : "rgba(226,85,43,0.08)") : "transparent",
        border: "none",
        cursor: "pointer",
        padding: "4px 10px",
        borderRadius: 8,
        minWidth: 48,
        minHeight: 44,
        transition: "background 0.15s",
      }}
    >
      <svg width={SIZE} height={SIZE} viewBox={`0 0 ${SIZE} ${SIZE}`} style={{ display: "block", flexShrink: 0 }}>
        {/* Background track */}
        <circle
          cx={SIZE / 2} cy={SIZE / 2} r={R}
          fill="none"
          stroke={hasTimer ? accent : trackColor}
          strokeWidth="2.5"
          opacity={hasTimer ? 0.18 : 1}
        />

        {/* Progress arc */}
        {hasTimer && !isDone && (
          <circle
            cx={SIZE / 2} cy={SIZE / 2} r={R}
            fill="none"
            stroke={accent}
            strokeWidth="2.5"
            strokeDasharray={`${progressDash} ${C}`}
            strokeLinecap="round"
            transform={`rotate(-90, ${SIZE / 2}, ${SIZE / 2})`}
          />
        )}

        {/* Done: full circle in muted */}
        {isDone && (
          <circle
            cx={SIZE / 2} cy={SIZE / 2} r={R}
            fill="none"
            stroke={muted}
            strokeWidth="2.5"
          />
        )}

        {/* Idle: clock face icon */}
        {!hasTimer && (
          <g opacity="0.5">
            <line
              x1={SIZE / 2} y1={SIZE / 2 - 7}
              x2={SIZE / 2} y2={SIZE / 2 - 1}
              stroke={muted} strokeWidth="1.5" strokeLinecap="round"
            />
            <line
              x1={SIZE / 2} y1={SIZE / 2}
              x2={SIZE / 2 + 4.5} y2={SIZE / 2 + 3}
              stroke={muted} strokeWidth="1.5" strokeLinecap="round"
            />
          </g>
        )}

        {/* Running pulse dot */}
        {isRunning && (
          <circle cx={SIZE / 2} cy={SIZE / 2} r={3} fill={accent} opacity={0.85} />
        )}
      </svg>

      {/* Time label */}
      {hasTimer && (
        <span
          style={{
            fontFamily: "var(--font-dm-mono, var(--font-mono))",
            fontSize: 9,
            fontWeight: 500,
            color: isDone ? muted : (isRunning ? ink : muted),
            lineHeight: 1,
            letterSpacing: "0.03em",
            userSelect: "none",
          }}
        >
          {isDone ? "done" : fmtCompact(remainMs)}
        </span>
      )}
    </button>
  )
}
