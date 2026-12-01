"use client"

import { useEffect, useRef } from "react"
import { track } from "@/lib/analytics"

/** Drop into any server page to fire a one-shot analytics event on mount. */
export function AnalyticsEvent({ event, props }: { event: string; props?: Record<string, unknown> }) {
  const fired = useRef(false)
  useEffect(() => {
    if (fired.current) return
    fired.current = true
    track(event, props)
  }, []) // eslint-disable-line react-hooks/exhaustive-deps
  return null
}
