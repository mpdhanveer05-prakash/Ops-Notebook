"use client"

import * as React from "react"

export type MascotPose = string

type MascotProps = {
  pose?: MascotPose
  size?: number
  seed?: string | number
  className?: string
}

function Mascot({ size = 64, className }: MascotProps) {
  return (
    <svg width={size} height={size} viewBox="0 0 64 64" aria-hidden="true" className={className}>
      <circle cx="32" cy="32" r="28" fill="currentColor" opacity="0.08" />
    </svg>
  )
}

export { Mascot }
