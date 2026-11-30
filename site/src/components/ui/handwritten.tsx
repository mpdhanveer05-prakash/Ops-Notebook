"use client"

import * as React from "react"
import { cn } from "@/lib/utils"

type HandwrittenProps = React.ComponentProps<"span"> & {
  as?: React.ElementType
  strength?: number
  seed?: string | number
}

function Handwritten({ as: Comp = "span", strength: _s, seed: _sd, className, children, ...props }: HandwrittenProps) {
  return (
    <Comp className={cn("font-serif italic", className)} {...props}>
      {children}
    </Comp>
  )
}

export { Handwritten }
