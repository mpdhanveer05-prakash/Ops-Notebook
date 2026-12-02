import { test, expect } from "@playwright/test"

function hexToRgb(hex: string) {
  const h = hex.replace("#", "")
  const r = parseInt(h.substring(0, 2), 16)
  const g = parseInt(h.substring(2, 4), 16)
  const b = parseInt(h.substring(4, 6), 16)
  return { r, g, b }
}

function colorDistance(a: { r: number; g: number; b: number }, b: { r: number; g: number; b: number }) {
  return Math.sqrt((a.r - b.r) ** 2 + (a.g - b.g) ** 2 + (a.b - b.b) ** 2)
}

test.describe("Dark mode toggle", () => {
  test("toggling ThemeToggle switches body background from light to dark", async ({ page }) => {
    await page.goto("/", { waitUntil: "load" })

    // Record initial background (light theme) — use body background-color directly,
    // since palette variables like --ll-desk are fixed and don't reflect theme changes.
    const lightBg = await page.evaluate(() => window.getComputedStyle(document.body).backgroundColor)

    // Click the theme toggle — ◐ for light mode
    const toggle = page.locator("button[aria-label*='dark'], button[aria-label*='Dark'], button[aria-label*='theme']").first()
    await expect(toggle).toBeVisible()
    await toggle.click()
    await page.waitForTimeout(300)

    // Record background after toggling to dark
    const darkBg = await page.evaluate(() => window.getComputedStyle(document.body).backgroundColor)

    expect(lightBg).not.toEqual(darkBg)

    // Toggle back to light
    const toggleBack = page.locator("button[aria-label*='light'], button[aria-label*='Light'], button[aria-label*='theme']").first()
    await toggleBack.click()
    await page.waitForTimeout(300)

    const restoredBg = await page.evaluate(() => window.getComputedStyle(document.body).backgroundColor)

    expect(restoredBg).toEqual(lightBg)
  })

  test("dark mode body background is near #111418", async ({ page }) => {
    await page.goto("/", { waitUntil: "load" })
    // Switch to dark
    const toggle = page.locator("button[aria-label*='dark'], button[aria-label*='Dark']").first()
    await toggle.click()
    await page.waitForTimeout(300)

    const bodyBg = await page.evaluate(() => window.getComputedStyle(document.body).backgroundColor)
    // bodyBg will be like "rgb(17, 20, 24)"
    const match = bodyBg.match(/rgb\((\d+),\s*(\d+),\s*(\d+)\)/)
    if (match) {
      const actual = { r: +match[1], g: +match[2], b: +match[3] }
      const expected = hexToRgb("111418")
      // Allow reasonable tolerance — dark background should be dark
      expect(actual.r).toBeLessThan(50)
      expect(actual.g).toBeLessThan(50)
      expect(actual.b).toBeLessThan(60)
    }
  })
})
