"use client"

import * as React from "react"

import { useSettings } from "@/lib/settings"

type Density = "comfortable" | "compact" | "calm"

export function Density({ value, children }: { value: Density; children: React.ReactNode }) {
  const { density } = useSettings()
  const d = density === "calm" ? "calm" : value
  return (
    <div data-density={d} style={{ display: "contents" }}>
      {children}
    </div>
  )
}
