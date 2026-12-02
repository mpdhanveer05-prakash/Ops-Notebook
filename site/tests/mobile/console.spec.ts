import { test, expect } from "@playwright/test"

const PAGES = ["/", "/courses/", "/courses/01-it-fundamentals/l01/", "/paths/", "/catalog/", "/progress/", "/contact/"]

for (const url of PAGES) {
  test(`No JS errors: ${url}`, async ({ page }) => {
    const errors: string[] = []

    page.on("console", (msg) => {
      if (msg.type() === "error") {
        const text = msg.text()
        if (text.includes("TypeError") || text.includes("ReferenceError")) {
          errors.push(`[console error] ${text}`)
        }
      }
    })

    page.on("pageerror", (err) => {
      const msg = err.message
      if (msg.includes("TypeError") || msg.includes("ReferenceError")) {
        errors.push(`[page error] ${msg}`)
      }
    })

    await page.goto(url, { waitUntil: "load" })
    // Allow time for deferred scripts and React hydration
    await page.waitForTimeout(500)

    expect(errors, `JS errors on ${url}:\n${errors.join("\n")}`).toHaveLength(0)
  })
}
