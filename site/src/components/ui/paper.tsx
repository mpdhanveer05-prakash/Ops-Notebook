"use client"

import * as React from "react"
import { cn } from "@/lib/utils"

export type PaperProps = React.ComponentProps<"div"> & {
  as?: React.ElementType
  stock?: string
  rules?: string
  size?: number | string
  tilt?: number | boolean
  edge?: unknown
  tape?: boolean | string
  tapeKind?: string
  shadow?: string
  seed?: string | number
}

function Paper({ as: Comp = "div", stock: _s, rules: _r, size: _sz, tilt: _t, edge: _e, tape: _tp, tapeKind: _tk, shadow: _sh, seed: _sd, className, children, ref, ...props }: PaperProps & { ref?: React.Ref<HTMLDivElement> }) {
  return (
    <Comp data-slot="paper" ref={ref} className={cn(className)} {...props}>
      {children}
    </Comp>
  )
}

function Fastener({ className, ...props }: React.ComponentProps<"div">) {
  return <div data-slot="fastener" className={cn(className)} {...props} />
}

export { Paper, Fastener }
