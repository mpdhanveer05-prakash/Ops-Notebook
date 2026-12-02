# Mobile Test Suite — Limitations

## Browser Engine Limitations

### Chromium Device Emulation vs Real Android Chrome
Playwright uses Chromium's built-in device emulation, which simulates viewport size, pixel density, touch events, and user-agent strings. It does **not** replicate the actual Android Chrome browser engine, its rendering pipeline, or its V8 JIT optimizations. Issues specific to Android Chrome's compositing, font loading, or rendering order will not be caught here.

### WebKit Desktop ≠ iOS Safari
Playwright's WebKit build is compiled from WebFork (a Playwright-maintained fork). It lacks iOS Safari's JIT, its Core Animation layer tree, its GPU-side compositing, and its specific font metrics. Text layout, scroll snap, and CSS `env()` safe-area behavior may differ on a real iPhone.

### No Real Touch Events
Playwright simulates pointer events (pointerdown/pointerup/pointermove) rather than native touch events (touchstart/touchend/touchmove). Pages using `addEventListener('touchstart', …)` directly may not respond. The 300ms tap delay, tap callout, and touch-action cancellation behavior are approximations, not the real stack.

### Samsung Internet Not Testable
Samsung Internet Browser uses its own Blink fork with proprietary extensions. It is not available as a Playwright target. Rendering in Samsung Internet (which has 20%+ market share on Android) must be tested on real hardware or a Samsung device emulator.

### Firefox Mobile ≠ Playwright Firefox
Playwright drives a Gecko-based desktop Firefox. It does not ship Firefox for Android (Fenix/GeckoView). Mobile-specific Gecko optimizations, font hinting, and GeckoView's scroll behavior are not covered.

### No Real GPU Rendering
All tests run in a software-rendered or headless context. GPU-accelerated compositing, CSS `will-change` behavior, WebGL, and canvas rendering performance are not tested. Visual artifacts from GPU layers (z-fighting, texture upload latency) will not appear.

### No Real Scrolling Momentum
Playwright cannot simulate inertial (momentum) scrolling. iOS's elastic over-scroll, Android's edge-glow effect, and scroll-snap momentum are not testable. Layout issues that only appear mid-inertia-scroll (e.g. sticky header flicker) require a real device.

## Coverage Gaps

- **iOS Safari 15 / 16 / 17 rendering differences** — Safari versions differ significantly in CSS feature support (container queries, `@supports`, `scrollbar-gutter`).
- **Low-memory behavior** — Safari aggressively discards off-screen tabs and can evict service workers; not replicable in Playwright.
- **Notch / Dynamic Island safe areas** — `env(safe-area-inset-*)` values are zero in Playwright; real devices with notches require hardware verification.
- **Offline / slow-network behavior** — Network condition emulation (`page.context().setOffline()`) is Chromium-only.
- **Samsung Internet, UC Browser, Opera Mini** — not available.
- **Screen readers on mobile** — VoiceOver (iOS) and TalkBack (Android) are not scriptable via Playwright.

## Recommended Physical Device QA

Before release, test on at minimum:
1. iPhone SE (2nd or 3rd gen) — Safari, iOS 16+
2. iPhone 14/15 — Safari with Dynamic Island
3. Samsung Galaxy (mid-range) — Chrome for Android + Samsung Internet
4. Google Pixel — Chrome for Android, Firefox for Android
5. iPad (9th gen or later) — Safari, split-view multitasking

Screenshot comparison tests (`layout.spec.ts`) require a one-time baseline capture (`npx playwright test --update-snapshots`) before they can assert regressions.
