"use client"

import * as React from "react"

import { Paper, type PaperProps } from "@/components/ui/paper"
import { useInk, useMergedRef } from "@/lib/ink/react"
import { titleMarkRecipe } from "@/lib/ink/recipes/paper-set-ink"
import { cn } from "@/lib/utils"

type PageElement = "div" | "main" | "article" | "section" | "form"
type PageWidth = "sm" | "md" | "lg" | "xl" | "full"

type PageProps = Omit<PaperProps, "as"> & {
  as?: PageElement
  width?: PageWidth
  holes?: boolean | string
  reinforced?: boolean
  stain?: boolean
  torn?: boolean | "top" | "bottom" | "both"
}

const WIDTH: Record<PageWidth, string> = { sm: "max-w-lg", md: "max-w-2xl", lg: "max-w-4xl", xl: "max-w-6xl", full: "max-w-none" }

function Page({ className, children, as = "div", width = "md", holes: _h, reinforced: _r, stain: _st, torn: _torn, tilt, seed, size, style, ...props }: PageProps) {
  return (
    <Paper
      data-slot="page"
      as={as}
      size={size}
      tilt={tilt}
      seed={seed}
      {...props}
      className={cn("mx-auto flex w-full flex-col gap-6 px-6 py-8 text-foreground sm:px-10 sm:py-10", WIDTH[width], className)}
      style={style}
    >
      {children}
    </Paper>
  )
}

function PageHeader({ className, ...props }: React.ComponentProps<"div">) {
  return <div data-slot="page-header" className={cn("flex flex-col gap-2", className)} {...props} />
}

type PageTitleProps = React.ComponentProps<"h1"> & {
  as?: "h1" | "h2" | "h3" | "p" | "div"
  underline?: string
  seed?: string | number
}

function PageTitle({ className, children, ref, as = "h1", underline = "single", seed, ...props }: PageTitleProps) {
  const Comp = as as React.ElementType
  const drawn = underline !== "none"
  const { hostRef, hostProps, node } = useInk({ recipe: titleMarkRecipe, params: { kind: drawn ? underline : "single" }, kind: "mark", seed, still: true })
  const merged = useMergedRef<HTMLElement>(drawn ? hostRef : undefined, ref as React.Ref<HTMLElement>)
  return (
    <Comp
      data-slot="page-title"
      ref={merged}
      {...(drawn && node ? hostProps : {})}
      className={cn("relative isolate w-fit font-script text-[2.6rem] leading-[1.08] font-bold text-balance pb-1.5", className)}
      {...props}
    >
      {drawn ? node : null}
      {children}
    </Comp>
  )
}

function PageDescription({ className, ...props }: React.ComponentProps<"p">) {
  return <p data-slot="page-description" className={cn("max-w-prose text-base text-muted-foreground", className)} {...props} />
}

function PageContent({ className, ...props }: React.ComponentProps<"div">) {
  return <div data-slot="page-content" className={cn("flex flex-1 flex-col gap-4", className)} {...props} />
}

function PageFooter({ className, ...props }: React.ComponentProps<"div">) {
  return <div data-slot="page-footer" className={cn("mt-auto flex items-center justify-between gap-4 pt-2 text-sm text-muted-foreground", className)} {...props} />
}

export { Page, PageHeader, PageTitle, PageDescription, PageContent, PageFooter }
export type { PageProps, PageTitleProps }
