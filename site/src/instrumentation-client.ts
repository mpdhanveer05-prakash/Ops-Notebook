import posthog from "posthog-js"

// Top-level code runs before React hydration (Next.js 15.3+ client instrumentation).
// The server-side `register()` export pattern does not apply here.
if (typeof window !== "undefined") {
  const key = process.env.NEXT_PUBLIC_POSTHOG_KEY
  const host = process.env.NEXT_PUBLIC_POSTHOG_HOST

  if (key && host) {
    const isProd = process.env.NODE_ENV === "production"
    const isDebug = process.env.NEXT_PUBLIC_POSTHOG_DEBUG === "true"

    if (isProd || isDebug) {
      const ph = posthog as unknown as { __loaded?: boolean } & typeof posthog
      if (!ph.__loaded) {
        posthog.init(key, {
          api_host: host,
          autocapture: false,
          capture_pageview: false,
          capture_pageleave: false,
          disable_session_recording: true,
          disable_surveys: true,
          person_profiles: "never",
          persistence: "localStorage",
          loaded: (p) => {
            if (isDebug) p.debug()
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
    }
  }
}
