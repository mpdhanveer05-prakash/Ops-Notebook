"use client"

import * as React from "react"

import { Toaster } from "@/components/ui/sonner"
import { TooltipProvider } from "@/components/ui/tooltip"
import { useSettings } from "@/lib/settings"

export function Providers({ children }: { children: React.ReactNode }) {
  const { density } = useSettings()
  const d = density === "calm" ? "calm" : "comfortable"
  return (
    <div data-density={d} style={{ display: "contents" }}>
      <TooltipProvider>{children}</TooltipProvider>
      <Toaster />
    </div>
  )
}
