import { test, expect } from "@playwright/test"

const NAV_LABELS = ["Courses", "Paths", "Catalog", "Progress", "Contact"]

test.describe("Navigation", () => {
  test.beforeEach(async ({ page }) => {
    await page.goto("/", { waitUntil: "load" })
  })

  test("mobile: hamburger visible, desktop nav hidden", async ({ page, viewport }) => {
    if (!viewport || viewport.width >= 1024) test.skip()
    const hamburger = page.locator("button.mobile-menu-btn")
    await expect(hamburger).toBeVisible()
    const desktopNav = page.locator("nav.site-nav-desktop")
    await expect(desktopNav).toBeHidden()
  })

  test("mobile: clicking hamburger opens overlay with all nav links", async ({ page, viewport }) => {
    if (!viewport || viewport.width >= 1024) test.skip()
    const hamburger = page.locator("button.mobile-menu-btn")
    await hamburger.click()
    const mobileNav = page.locator("#mobile-nav")
    await expect(mobileNav).toBeVisible()
    for (const label of NAV_LABELS) {
      await expect(mobileNav.getByText(label)).toBeVisible()
    }
  })

  test("mobile: clicking a nav link closes the overlay", async ({ page, viewport }) => {
    if (!viewport || viewport.width >= 1024) test.skip()
    const hamburger = page.locator("button.mobile-menu-btn")
    await hamburger.click()
    const mobileNav = page.locator("#mobile-nav")
    await mobileNav.getByText("Courses").click()
    await expect(mobileNav).toBeHidden()
  })

  test("mobile: Escape key closes the overlay", async ({ page, viewport }) => {
    if (!viewport || viewport.width >= 1024) test.skip()
    const hamburger = page.locator("button.mobile-menu-btn")
    await hamburger.click()
    await page.locator("#mobile-nav").waitFor({ state: "visible" })
    await page.keyboard.press("Escape")
    await expect(page.locator("#mobile-nav")).toBeHidden()
  })

  test("desktop: nav visible, hamburger hidden", async ({ page, viewport }) => {
    if (!viewport || viewport.width < 1024) test.skip()
    const hamburger = page.locator("button.mobile-menu-btn")
    await expect(hamburger).toBeHidden()
    const desktopNav = page.locator("nav[aria-label='Site']")
    await expect(desktopNav).toBeVisible()
  })
})
