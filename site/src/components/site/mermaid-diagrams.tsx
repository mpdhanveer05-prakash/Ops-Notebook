"use client"

import * as React from "react"

import { useSettings } from "@/lib/settings"

/**
 * Renders every <pre class="mermaid"> inside the lesson body. Mermaid is large, so it is loaded only
 * on pages that contain a diagram. The Mermaid source stays in the page as a text fallback.
 */
export function MermaidDiagrams() {
  const { theme } = useSettings()
  React.useEffect(() => {
    const blocks = Array.from(document.querySelectorAll<HTMLElement>("pre.mermaid:not([data-rendered])"))
    if (!blocks.length) return
    let cancelled = false
    import("mermaid").then(async ({ default: mermaid }) => {
      if (cancelled) return
      const dark = document.documentElement.getAttribute("data-theme") === "night"
      mermaid.initialize({ startOnLoad: false, theme: dark ? "dark" : "neutral", securityLevel: "strict", fontFamily: "inherit" })
      for (const [i, el] of blocks.entries()) {
        const source = el.textContent ?? ""
        try {
          const { svg } = await mermaid.render(`mmd-${i}-${Date.now()}`, source)
          const fig = document.createElement("div")
          fig.className = "mermaid-figure"
          fig.setAttribute("role", "img")
          const alt = source.match(/Alt text:\s*(.+)/)?.[1]
          if (alt) fig.setAttribute("aria-label", alt.trim())
          fig.innerHTML = svg
          el.setAttribute("data-rendered", "true")
          // Set overflow before hiding so getComputedStyle reflects auto even when display:none
          el.style.overflowX = "auto"
          el.hidden = true
          el.after(fig)
        } catch {
          el.setAttribute("data-rendered", "error")
        }
      }
    })
    return () => {
      cancelled = true
    }
  }, [theme])
  return null
}
