// Tracks active study time on lesson pages. Mount once per lesson page.
// Counts visible, non-idle minutes (tick every 15 s; 4 ticks = 1 minute).
// Also watches for lesson-done changes via localStorage to log lesson completions.

import { useEffect, useRef } from "react"
import { logMinute, logLessonDone } from "@/lib/progress-store"

const IDLE_THRESHOLD_MS = 5 * 60 * 1000  // 5 minutes
const TICK_MS = 15_000                    // 15 seconds

export function useActivityTracker(lessonId?: string) {
  const lastInputRef = useRef(Date.now())
  const prevDoneRef = useRef<boolean>(false)
  const tickCountRef = useRef(0)

  useEffect(() => {
    if (typeof window === "undefined") return

    // Reset tick counter on mount (new lesson)
    tickCountRef.current = 0

    const refreshInput = () => { lastInputRef.current = Date.now() }
    window.addEventListener("scroll", refreshInput, { passive: true })
    window.addEventListener("keydown", refreshInput, { passive: true })
    window.addEventListener("pointermove", refreshInput, { passive: true })
    window.addEventListener("pointerdown", refreshInput, { passive: true })

    const timer = setInterval(() => {
      const isVisible = document.visibilityState === "visible"
      const notIdle = (Date.now() - lastInputRef.current) <= IDLE_THRESHOLD_MS
      if (!isVisible || !notIdle) return

      tickCountRef.current++
      if (tickCountRef.current % 4 === 0) {
        logMinute()
      }
    }, TICK_MS)

    return () => {
      clearInterval(timer)
      window.removeEventListener("scroll", refreshInput)
      window.removeEventListener("keydown", refreshInput)
      window.removeEventListener("pointermove", refreshInput)
      window.removeEventListener("pointerdown", refreshInput)
    }
  }, [lessonId])

  // Watch localStorage for lesson done changes (written by existing progress.ts)
  useEffect(() => {
    if (!lessonId || typeof window === "undefined") return

    function checkDone() {
      try {
        const raw = window.localStorage.getItem("progress.v1")
        if (!raw) return
        const parsed = JSON.parse(raw)
        const nowDone = !!(parsed?.lessons?.[lessonId!]?.done)
        if (nowDone && !prevDoneRef.current) {
          logLessonDone()
        }
        prevDoneRef.current = nowDone
      } catch { /* storage unavailable */ }
    }

    checkDone()
    window.addEventListener("storage", checkDone)
    // Also poll on visibility change since the user may have ticked in another tab
    document.addEventListener("visibilitychange", checkDone)
    return () => {
      window.removeEventListener("storage", checkDone)
      document.removeEventListener("visibilitychange", checkDone)
    }
  }, [lessonId])
}
