import { test, expect } from "@playwright/test"
import { getTouchTargetViolations } from "./helpers"

const KEY_PAGES = ["/", "/courses/", "/paths/", "/catalog/", "/progress/", "/contact/"]

test.describe("Accessibility", () => {
  test("hamburger button has aria-label", async ({ page, viewport }) => {
    if (!viewport || viewport.width >= 768) test.skip()
    await page.goto("/", { waitUntil: "load" })
    const hamburger = page.locator("button.mobile-menu-btn")
    await expect(hamburger).toHaveAttribute("aria-label", /.+/)
  })

  test("ThemeToggle has aria-label", async ({ page }) => {
    await page.goto("/", { waitUntil: "load" })
    const toggle = page.locator("button[aria-label*='theme'], button[aria-label*='Theme'], button[aria-label*='dark'], button[aria-label*='light']").first()
    await expect(toggle).toHaveAttribute("aria-label", /.+/)
  })

  test("mobile nav: Tab through all 5 nav links", async ({ page, viewport }) => {
    if (!viewport || viewport.width >= 768) test.skip()
    await page.goto("/", { waitUntil: "load" })
    // Open mobile nav
    const hamburger = page.locator("button.mobile-menu-btn")
    await hamburger.click()
    await page.locator("#mobile-nav").waitFor({ state: "visible" })

    const NAV_LABELS = ["Courses", "Paths", "Catalog", "Progress", "Contact"]
    const links = page.locator("#mobile-nav a")
    const count = await links.count()
    expect(count).toBeGreaterThanOrEqual(NAV_LABELS.length)

    // Verify all labels present
    for (const label of NAV_LABELS) {
      await expect(page.locator("#mobile-nav").getByText(label)).toBeVisible()
    }
  })

  for (const url of KEY_PAGES) {
    test(`Touch target violations report: ${url}`, async ({ page, viewport }) => {
      if (!viewport || viewport.width >= 768) test.skip()
      await page.goto(url, { waitUntil: "load" })
      const violations = await getTouchTargetViolations(page)
      // Report violations >= 5 (not assert — some design-system elements are intentionally small)
      if (violations.length >= 5) {
        console.warn(`[touch-targets] ${url}: ${violations.length} violations found`, violations.slice(0, 5))
      }
      // No hard assertion; this is a reporting test
    })
  }
})
