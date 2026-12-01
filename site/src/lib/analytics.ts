"use client"

import posthog from "posthog-js"

export const EVENTS = {
  PAGEVIEW: "$pageview",
  COURSE_OPENED: "course_opened",
  LESSON_STARTED: "lesson_started",
  LESSON_COMPLETED: "lesson_completed",
  LESSON_NAVIGATED: "lesson_navigated",
  LAB_OPENED: "lab_opened",
  PATH_VIEWED: "path_viewed",
  SEARCH_OPENED: "search_opened",
  SEARCH_PERFORMED: "search_performed",
  CONTACT_CLICKED: "contact_clicked",
  THEME_TOGGLED: "theme_toggled",
} as const

function sanitizeUrl(url: string): string {
  try {
    const u = new URL(url)
    return u.origin + u.pathname
  } catch {
    return url.split("?")[0].split("#")[0]
  }
}

function isEnabled(): boolean {
  if (typeof window === "undefined") return false
  // posthog.__loaded is an internal flag; cast to access it safely
  if (!(posthog as unknown as { __loaded?: boolean }).__loaded) return false
  if (posthog.has_opted_out_capturing()) return false
  return true
}

export function track(event: string, props?: Record<string, unknown>): void {
  try {
    if (!isEnabled()) return
    posthog.capture(event, props)
  } catch {
    // analytics must never break the app
  }
}

export function trackPageview(): void {
  if (typeof window === "undefined") return
  track(EVENTS.PAGEVIEW, {
    $current_url: sanitizeUrl(window.location.href),
    $referrer: document.referrer ? sanitizeUrl(document.referrer) : "",
  })
}

export function optOut(): void {
  if (typeof window === "undefined") return
  if ((posthog as unknown as { __loaded?: boolean }).__loaded) posthog.opt_out_capturing()
}

export function optIn(): void {
  if (typeof window === "undefined") return
  if ((posthog as unknown as { __loaded?: boolean }).__loaded) posthog.opt_in_capturing()
}
