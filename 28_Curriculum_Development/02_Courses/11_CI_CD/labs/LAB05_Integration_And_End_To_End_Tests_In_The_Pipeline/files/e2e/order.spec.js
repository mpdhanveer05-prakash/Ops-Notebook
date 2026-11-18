// Playwright smoke test: place an order through the web page and wait for CONFIRMED.
const { test, expect } = require("@playwright/test");

test("place an order and see it confirmed", async ({ page }) => {
  await page.goto("/");
  await page.selectOption("#item", "espresso");
  await page.fill("#quantity", "1");
  await page.click("#place");
  await expect(page.getByTestId("status")).toContainText("CONFIRMED", { timeout: 20000 });
});
