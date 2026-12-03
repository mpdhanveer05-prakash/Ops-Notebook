# Analytics — Ops Notebook

PostHog is used for privacy-first usage analytics. No personal data, no session recordings, no user identification.

---

## Environment variables

| Variable | Required | Description |
|---|---|---|
| `NEXT_PUBLIC_POSTHOG_KEY` | Yes (prod) | PostHog project API key (`phc_...`) |
| `NEXT_PUBLIC_POSTHOG_HOST` | Yes (prod) | PostHog ingest host (e.g. `https://eu.i.posthog.com`) |
| `NEXT_PUBLIC_POSTHOG_DEBUG` | No | Set to `"true"` to enable analytics in dev/preview |

Analytics is **disabled by default in development and Cloudflare preview builds**. To test locally:

```
NEXT_PUBLIC_POSTHOG_KEY=phc_... NEXT_PUBLIC_POSTHOG_DEBUG=true npm run dev
```

---

## GitHub Actions setup

`NEXT_PUBLIC_*` variables are baked into the JavaScript bundle **at build time** in GitHub Actions — Cloudflare Pages environment variables are never injected into the build, because the site is deployed as pre-built static files.

1. Open **GitHub repository > Settings > Secrets and variables > Actions**
2. Under **Secrets**, add `NEXT_PUBLIC_POSTHOG_KEY` (your `phc_...` key)
3. Under **Variables**, add `NEXT_PUBLIC_POSTHOG_HOST` (e.g. `https://eu.i.posthog.com`)
4. Push a commit to `main` to trigger a new build — the values are injected by the "Build static site" step in `.github/workflows/deploy.yml`

> **Note:** Cloudflare Pages environment variables have no effect on analytics, because the Next.js build runs in GitHub Actions, not in Cloudflare.

---

## Events tracked

| Event | When | Key properties |
|---|---|---|
| `$pageview` | Every SPA route change | `$current_url` (no query/fragment), `$referrer` (no query/fragment) |
| `course_opened` | Course index page visited | `course_id` |
| `lesson_started` | 5 s of dwell on a lesson page | `lesson_id`, `course_id` |
| `lesson_completed` | "Mark lesson complete" clicked (incomplete → complete only) | `lesson_id`, `course_id` |
| `lesson_navigated` | Dot or prev/next button clicked | `from_lesson_id`, `to_lesson_id`, `direction`, `course_id` |
| `lab_opened` | Lab guide page visited | `course_id`, `lab_id` |
| `path_viewed` | Career path page visited | `path_slug` |
| `search_opened` | Search dialog opened (button or Ctrl+K) | — |
| `search_performed` | Search results returned | `query_length`, `result_count` (never raw query text) |
| `contact_clicked` | Contact card link clicked | `destination` ("gmail" / "linkedin" / "instagram") |
| `theme_toggled` | Light ↔ dark theme switched | `to_theme` |

---

## Privacy controls

- `autocapture: false` — no automatic click/form capture
- `capture_pageview: false` — pageviews fired manually per route change
- `disable_session_recording: true` — no screen recordings
- `disable_surveys: true` — no survey popups
- `person_profiles: "never"` — no user identity profiles created
- URLs are sanitised: query strings and fragments are stripped before capture
- Raw search query text is never captured — only query length and result count

### User opt-out

Learners can disable analytics in **Settings (gear icon) → Share usage analytics** (uncheck). The preference is persisted in `localStorage` and respected immediately — no subsequent events are sent until the learner re-enables.

---

## PostHog dashboard setup (recommended)

1. **Lesson funnel**: create a Funnel insight filtering on `lesson_started` → `lesson_completed` grouped by `course_id`
2. **Course popularity**: Trends on `course_opened`, grouped by `course_id`
3. **Search gap**: Trends on `search_performed` where `result_count = 0` — indicates content gaps
4. **Path adoption**: Trends on `path_viewed`, grouped by `path_slug`
5. **Theme adoption**: Trends on `theme_toggled`, grouped by `to_theme`

---

## Architecture notes

- Initialised in `src/instrumentation-client.ts` — runs once on the client before React, avoids Strict Mode double-init
- Central module at `src/lib/analytics.ts` — all PostHog calls go through `track()` which applies the enabled-check guard
- SPA pageviews: `PostHogPageview` component in `layout.tsx` fires `$pageview` on each `usePathname()` change
- Server pages (course, path, lab, contact) use client components (`AnalyticsEvent`, `ContactCards`) that fire on mount
- Errors in analytics calls are silently caught — analytics never breaks navigation or progress
