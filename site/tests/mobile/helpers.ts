import type { Page } from "@playwright/test"

export interface OverflowElement {
  tag: string
  className: string
  scrollWidth: number
  clientWidth: number
}

export interface TouchTargetViolation {
  tag: string
  text: string
  height: number
  width: number
}

/** Returns elements that overflow horizontally (excluding scrollable containers). */
export async function checkNoHorizontalOverflow(page: Page): Promise<OverflowElement[]> {
  return page.evaluate(() => {
    // Returns true if any ancestor creates a containing block that clips or
    // contains this element's overflow (overflowX: auto, scroll, hidden, or clip).
    // Elements inside hidden/clip ancestors cannot cause page-level horizontal scrolling.
    function isInsideContainingBlock(el: HTMLElement): boolean {
      let parent = el.parentElement
      while (parent && parent !== document.documentElement) {
        const ox = window.getComputedStyle(parent).overflowX
        if (ox === "auto" || ox === "scroll" || ox === "hidden" || ox === "clip") return true
        parent = parent.parentElement
      }
      return false
    }

    const results: Array<{ tag: string; className: string; scrollWidth: number; clientWidth: number }> = []
    const all = document.querySelectorAll("*")
    for (const el of all) {
      const e = el as HTMLElement
      // Skip elements with zero client width — they are not rendered (inside display:none
      // parents). Firefox may still report a non-zero scrollWidth for them, unlike Chrome/WebKit.
      if (e.clientWidth === 0) continue
      if (e.scrollWidth > e.clientWidth + 1) {
        const style = window.getComputedStyle(e)
        const overflow = style.overflowX
        if (overflow !== "auto" && overflow !== "scroll") {
          // Skip elements inside a containing block — they can't cause page-level overflow.
          if (isInsideContainingBlock(e)) continue
          // Skip elements using intentional text truncation (ellipsis).
          if (style.textOverflow === "ellipsis") continue
          results.push({
            tag: e.tagName.toLowerCase(),
            className: e.className?.toString()?.slice(0, 80) ?? "",
            scrollWidth: e.scrollWidth,
            clientWidth: e.clientWidth,
          })
        }
      }
    }
    return results
  })
}

/** Returns interactive elements whose touch target is smaller than 40×40 px. */
export async function getTouchTargetViolations(page: Page): Promise<TouchTargetViolation[]> {
  return page.evaluate(() => {
    const selectors = 'button, a, [role="button"]'
    const results: Array<{ tag: string; text: string; height: number; width: number }> = []
    for (const el of document.querySelectorAll(selectors)) {
      const rect = el.getBoundingClientRect()
      if (rect.height < 40 || rect.width < 40) {
        const e = el as HTMLElement
        results.push({
          tag: e.tagName.toLowerCase(),
          text: e.textContent?.trim().slice(0, 60) ?? "",
          height: Math.round(rect.height),
          width: Math.round(rect.width),
        })
      }
    }
    return results
  })
}
