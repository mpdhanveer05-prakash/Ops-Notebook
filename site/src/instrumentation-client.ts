import posthog from "posthog-js"

export function register() {
  if (typeof window === "undefined") return

  const key = process.env.NEXT_PUBLIC_POSTHOG_KEY
  const host = process.env.NEXT_PUBLIC_POSTHOG_HOST
  if (!key || !host) return

  const isProd = process.env.NODE_ENV === "production"
  const isDebug = process.env.NEXT_PUBLIC_POSTHOG_DEBUG === "true"
  if (!isProd && !isDebug) return

  const ph = posthog as unknown as { __loaded?: boolean } & typeof posthog
  if (ph.__loaded) return

  posthog.init(key, {
    api_host: host,
    autocapture: false,
    capture_pageview: false,     // fired manually via PostHogPageview on each route change
    capture_pageleave: false,
    disable_session_recording: true,
    disable_surveys: true,
    person_profiles: "never",
    persistence: "localStorage",
    loaded: (p) => {
      if (isDebug) p.debug()
      // Respect the user's analytics preference stored in settings.v1
      try {
        const raw = window.localStorage.getItem("settings.v1")
        if (raw) {
          const parsed = JSON.parse(raw) as { analyticsEnabled?: boolean }
          if (parsed.analyticsEnabled === false) p.opt_out_capturing()
        }
      } catch {}
    },
  })
}
