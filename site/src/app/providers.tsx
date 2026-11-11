"use client"

import * as React from "react"

import { Toaster } from "@/components/ui/sonner"
import { TooltipProvider } from "@/components/ui/tooltip"
import { InkProvider } from "@/lib/ink/react"
import { useSettings } from "@/lib/settings"

export function Providers({ children }: { children: React.ReactNode }) {
  const { density } = useSettings()
  return (
    <InkProvider density={density === "calm" ? "calm" : "comfortable"}>
      <TooltipProvider>{children}</TooltipProvider>
      <Toaster />
    </InkProvider>
  )
}
