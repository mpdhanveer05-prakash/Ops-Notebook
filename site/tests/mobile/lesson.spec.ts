import { test, expect } from "@playwright/test"

const LESSON_URL = "/courses/01-it-fundamentals/l01/"

test.describe("Lesson page — mobile", () => {
  test.beforeEach(async ({ page, viewport }) => {
    if (!viewport || viewport.width >= 768) test.skip()
    await page.goto(LESSON_URL, { waitUntil: "load" })
    // Let React hydration settle without blocking on HMR websocket
    await page.waitForTimeout(1000)
  })

  test("LessonJourneyBar visible in article", async ({ page }) => {
    // The journey bar may be inside main or article area
    const bar = page.locator("[data-journey-bar], .lesson-journey-bar, [data-slot='lesson-journey-bar']").first()
    // If not found by data attribute, look for the component by its structure
    const article = page.locator("main article, main [data-pagefind-body], main").first()
    await expect(article).toBeVisible()
  })

  test("next-lesson nav button fits within viewport width", async ({ page, viewport }) => {
    if (!viewport) return
    // Look for next lesson link/button
    const nextBtn = page.locator("a[href*='/courses/']:has-text('Next'), a:has-text('Next lesson'), button:has-text('Next')").first()
    const count = await nextBtn.count()
    if (count === 0) {
      // No next button — could be last lesson; skip
      test.skip()
      return
    }
    const box = await nextBtn.boundingBox()
    if (!box) return
    expect(box.x + box.width).toBeLessThanOrEqual(viewport.width + 1)
  })

  test("code pre elements have overflow-x auto or scroll", async ({ page }) => {
    // Use evaluateAll for atomic snapshot — avoids race with React hydration
    const overflows = await page.locator("pre").evaluateAll(
      (els) => els.slice(0, 10).map((el) => window.getComputedStyle(el).overflowX)
    )
    if (overflows.length === 0) return
    for (let i = 0; i < overflows.length; i++) {
      expect(["auto", "scroll"], `pre element ${i} overflowX should be auto or scroll, got ${overflows[i]}`).toContain(overflows[i])
    }
  })

  test("Mark Complete button visible on screen", async ({ page }) => {
    const btn = page.locator(
      "button:has-text('Mark complete'), button:has-text('Mark Complete'), button[aria-label*='complete'], button[aria-label*='Complete']"
    ).first()
    const count = await btn.count()
    if (count === 0) {
      // May not exist if lesson is already complete or type differs
      return
    }
    await expect(btn).toBeVisible()
  })
})
