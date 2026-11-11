"use client"

import * as React from "react"

import { InkProvider } from "@/lib/ink/react"
import { useSettings } from "@/lib/settings"

type Density = "comfortable" | "compact" | "calm"

/**
 * Sets Looseleaf's density for a region (plan §5A.3): comfortable for home and simulations,
 * compact for module/path pages, calm for dense tables. A learner's "calm everywhere" choice wins.
 */
export function Density({ value, children }: { value: Density; children: React.ReactNode }) {
  const { density } = useSettings()
  return <InkProvider density={density === "calm" ? "calm" : value}>{children}</InkProvider>
}
