"use client"

import * as React from "react"

export type TimerStatus = "idle" | "running" | "paused" | "done"

interface InternalState {
  totalMs: number
  accMs: number       // accumulated ms before the current run
  startedAt: number   // performance.now() when status became "running"
  status: TimerStatus
}

export interface DragDialContextValue {
  totalMs: number
  remainMs: number
  status: TimerStatus
  isExpanded: boolean
  setDuration: (ms: number) => void
  start: () => void
  pause: () => void
  reset: () => void
  setExpanded: (open: boolean) => void
}

export const MAX_DIAL_MS = 60 * 60 * 1000 // 60 minutes = full circle
const LS_KEY = "drag-dial-timer"

function defaultState(): InternalState {
  return { totalMs: 0, accMs: 0, startedAt: 0, status: "idle" }
}

function loadState(): InternalState {
  if (typeof window === "undefined") return defaultState()
  try {
    const raw = window.localStorage.getItem(LS_KEY)
    if (!raw) return defaultState()
    const p = JSON.parse(raw) as { totalMs: number; accMs: number; startedAt: number; status: TimerStatus }
    if (p.status === "running") {
      // startedAt was saved as Date.now() (wall clock)
      const wallElapsed = Date.now() - p.startedAt
      const totalAcc = p.accMs + wallElapsed
      if (totalAcc >= p.totalMs) {
        return { totalMs: p.totalMs, accMs: p.totalMs, startedAt: 0, status: "done" }
      }
      return { totalMs: p.totalMs, accMs: totalAcc, startedAt: performance.now(), status: "running" }
    }
    return { totalMs: p.totalMs || 0, accMs: p.accMs || 0, startedAt: 0, status: p.status || "idle" }
  } catch { return defaultState() }
}

function saveState(s: InternalState) {
  try {
    const toSave = { ...s, startedAt: s.status === "running" ? Date.now() : 0 }
    window.localStorage.setItem(LS_KEY, JSON.stringify(toSave))
  } catch {}
}

function playChime() {
  try {
    const ctx = new AudioContext()
    const beeps: [number, number][] = [[880, 0], [880, 0.32], [1320, 0.64]]
    beeps.forEach(([freq, t]) => {
      const osc = ctx.createOscillator()
      const gain = ctx.createGain()
      osc.connect(gain)
      gain.connect(ctx.destination)
      osc.frequency.value = freq
      osc.type = "sine"
      gain.gain.setValueAtTime(0.001, ctx.currentTime + t)
      gain.gain.linearRampToValueAtTime(0.28, ctx.currentTime + t + 0.02)
      gain.gain.exponentialRampToValueAtTime(0.001, ctx.currentTime + t + 0.38)
      osc.start(ctx.currentTime + t)
      osc.stop(ctx.currentTime + t + 0.42)
    })
    setTimeout(() => ctx.close(), 2200)
  } catch {}
}

const DragDialContext = React.createContext<DragDialContextValue | null>(null)

export function DragDialTimerProvider({ children }: { children: React.ReactNode }) {
  const [state, setState] = React.useState<InternalState>(() => defaultState())
  const [displayRemainMs, setDisplayRemainMs] = React.useState(0)
  const [isExpanded, setIsExpanded] = React.useState(false)
  const stateRef = React.useRef<InternalState>(state)
  const chimeFiredRef = React.useRef(false)
  const rafRef = React.useRef<number>(0)
  const bgTimeoutRef = React.useRef<ReturnType<typeof setTimeout> | undefined>(undefined)

  // Keep stateRef in sync
  React.useEffect(() => { stateRef.current = state }, [state])

  // Load persisted state on mount
  React.useEffect(() => {
    const loaded = loadState()
    chimeFiredRef.current = loaded.status === "done"
    // eslint-disable-next-line react-hooks/set-state-in-effect
    setState(loaded)
    stateRef.current = loaded
    // eslint-disable-next-line react-hooks/set-state-in-effect
    setDisplayRemainMs(loaded.status === "running"
      ? Math.max(0, loaded.totalMs - loaded.accMs)
      : Math.max(0, loaded.totalMs - loaded.accMs))
  }, [])

  // rAF loop for smooth display
  React.useEffect(() => {
    function tick() {
      const s = stateRef.current
      if (s.status === "running") {
        const elapsed = s.accMs + (performance.now() - s.startedAt)
        const remain = Math.max(0, s.totalMs - elapsed)
        setDisplayRemainMs(remain)
        if (remain === 0 && !chimeFiredRef.current) {
          chimeFiredRef.current = true
          setState(prev => {
            const next: InternalState = { ...prev, status: "done", accMs: prev.totalMs }
            stateRef.current = next
            saveState(next)
            return next
          })
          playChime()
          return
        }
      }
      rafRef.current = requestAnimationFrame(tick)
    }
    rafRef.current = requestAnimationFrame(tick)
    return () => cancelAnimationFrame(rafRef.current)
  }, [])

  // setTimeout for background tab completion
  React.useEffect(() => {
    clearTimeout(bgTimeoutRef.current)
    if (state.status === "running") {
      const remaining = state.totalMs - state.accMs - (performance.now() - state.startedAt)
      if (remaining > 0) {
        bgTimeoutRef.current = setTimeout(() => {
          if (chimeFiredRef.current) return
          chimeFiredRef.current = true
          setState(prev => {
            if (prev.status !== "running") return prev
            const next: InternalState = { ...prev, status: "done", accMs: prev.totalMs }
            stateRef.current = next
            saveState(next)
            return next
          })
          setDisplayRemainMs(0)
          playChime()
        }, remaining)
      }
    }
    return () => clearTimeout(bgTimeoutRef.current)
  }, [state.status, state.totalMs, state.accMs, state.startedAt])

  function setDuration(ms: number) {
    const clamped = Math.min(MAX_DIAL_MS, Math.max(0, Math.round(ms)))
    setState(prev => {
      const next: InternalState = { ...prev, totalMs: clamped, accMs: 0, startedAt: 0, status: "idle" }
      stateRef.current = next
      saveState(next)
      return next
    })
    chimeFiredRef.current = false
    setDisplayRemainMs(clamped)
  }

  function start() {
    setState(prev => {
      if (prev.status === "running" || prev.totalMs === 0) return prev
      const next: InternalState = { ...prev, status: "running", startedAt: performance.now() }
      stateRef.current = next
      chimeFiredRef.current = false
      saveState(next)
      return next
    })
  }

  function pause() {
    setState(prev => {
      if (prev.status !== "running") return prev
      const elapsed = performance.now() - prev.startedAt
      const next: InternalState = { ...prev, status: "paused", accMs: prev.accMs + elapsed }
      stateRef.current = next
      setDisplayRemainMs(Math.max(0, next.totalMs - next.accMs))
      saveState(next)
      return next
    })
  }

  function reset() {
    setState(prev => {
      const next: InternalState = { totalMs: prev.totalMs, accMs: 0, startedAt: 0, status: "idle" }
      stateRef.current = next
      chimeFiredRef.current = false
      saveState(next)
      return next
    })
    setDisplayRemainMs(state.totalMs)
  }

  const remainMs = state.status === "running"
    ? displayRemainMs
    : Math.max(0, state.totalMs - state.accMs)

  const value: DragDialContextValue = {
    totalMs: state.totalMs,
    remainMs,
    status: state.status,
    isExpanded,
    setDuration,
    start,
    pause,
    reset,
    setExpanded: setIsExpanded,
  }

  return <DragDialContext.Provider value={value}>{children}</DragDialContext.Provider>
}

export function useDragDial(): DragDialContextValue {
  const ctx = React.useContext(DragDialContext)
  if (!ctx) throw new Error("useDragDial must be used inside DragDialTimerProvider")
  return ctx
}
