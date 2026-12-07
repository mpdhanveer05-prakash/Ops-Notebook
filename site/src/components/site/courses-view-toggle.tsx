"use client"

import * as React from "react"
import { useRouter, useSearchParams, usePathname } from "next/navigation"
import { SkillMap, SkillMapList } from "@/components/site/skill-map"

function SegmentedControl({ value, onChange }: { value: "list" | "map"; onChange: (v: "list" | "map") => void }) {
  const opts = [{ value: "list", label: "List" }, { value: "map", label: "Map" }] as const
  return (
    <div role="radiogroup" style={{ display: "flex", border: "1px solid var(--ll-pencil-mark)", borderRadius: 6, overflow: "hidden" }}>
      {opts.map((opt, i) => {
        const checked = opt.value === value
        return (
          <button
            key={opt.value}
            type="button"
            role="radio"
            aria-checked={checked}
            tabIndex={checked ? 0 : -1}
            onClick={() => onChange(opt.value)}
            onKeyDown={(e) => {
              if (e.key === "ArrowRight") { e.preventDefault(); onChange(opts[(i + 1) % opts.length].value) }
              else if (e.key === "ArrowLeft") { e.preventDefault(); onChange(opts[(i - 1 + opts.length) % opts.length].value) }
            }}
            style={{
              height: 32, padding: "0 16px",
              fontFamily: "var(--font-mono)", fontSize: 12.5, fontWeight: 500,
              whiteSpace: "nowrap", border: "none",
              borderLeft: i > 0 ? "1px solid var(--ll-pencil-mark)" : "none",
              cursor: "pointer",
              background: checked ? "var(--ll-ink)" : "transparent",
              color: checked ? "var(--ll-desk)" : "var(--ll-ink-soft)",
            }}
          >
            {opt.label}
          </button>
        )
      })}
    </div>
  )
}

export function CoursesViewToggle() {
  const router = useRouter()
  const pathname = usePathname()
  const params = useSearchParams()
  const view = (params.get("view") === "map" ? "map" : "list") as "list" | "map"
  const [isNarrow, setIsNarrow] = React.useState(false)
  React.useEffect(() => {
    // eslint-disable-next-line react-hooks/set-state-in-effect
    setIsNarrow(window.innerWidth < 760)
    const handler = () => setIsNarrow(window.innerWidth < 760)
    window.addEventListener("resize", handler)
    return () => window.removeEventListener("resize", handler)
  }, [])

  function setView(v: "list" | "map") {
    const newParams = new URLSearchParams(params.toString())
    if (v === "list") newParams.delete("view")
    else newParams.set("view", "map")
    router.replace(`${pathname}?${newParams.toString()}`, { scroll: false })
  }

  if (view === "list") {
    return (
      <div style={{ display: "flex", justifyContent: "flex-end", padding: "0 0 16px" }}>
        <SegmentedControl value="list" onChange={setView} />
      </div>
    )
  }

  return (
    <div>
      <div style={{ display: "flex", justifyContent: "flex-end", padding: "0 0 16px" }}>
        <SegmentedControl value="map" onChange={setView} />
      </div>
      {isNarrow ? <SkillMapList /> : <SkillMap />}
    </div>
  )
}
