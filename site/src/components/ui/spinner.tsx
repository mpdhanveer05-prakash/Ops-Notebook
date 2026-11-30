"use client"

import * as React from "react"
import { cn } from "@/lib/utils"

type SpinnerProps = {
  size?: number
  variant?: string
  className?: string
}

function Spinner({ size = 16, className }: SpinnerProps) {
  return (
    <span
      role="status"
      aria-label="Loading"
      className={cn("inline-block animate-spin rounded-full border-2 border-current border-t-transparent", className)}
      style={{ width: size, height: size }}
    />
  )
}

export { Spinner }
export type { SpinnerProps }
