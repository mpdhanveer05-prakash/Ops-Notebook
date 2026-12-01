// @ts-nocheck
"use client"

import * as React from "react"
import * as Lucide from "lucide-react"

import { cn } from "@/lib/utils"

function toPascalCase(name: string): string {
  return name
    .split("-")
    .map((w) => (w.length > 0 ? w[0].toUpperCase() + w.slice(1) : ""))
    .join("")
}

// Icon names used in this project that differ from their Lucide PascalCase equivalent
const OVERRIDES: Record<string, string> = {
  "square-check": "SquareCheck",
  "circle-check": "CircleCheck",
  "circle-x": "CircleX",
  "triangle-alert": "TriangleAlert",
  "octagon-x": "OctagonX",
  "loader-circle": "LoaderCircle",
  "panel-left": "PanelLeft",
  "panel-left-close": "PanelLeftClose",
  "panel-left-open": "PanelLeftOpen",
  "arrow-up-right": "ArrowUpRight",
  "chevrons-up-down": "ChevronsUpDown",
  "chevron-right": "ChevronRight",
  "chevron-left": "ChevronLeft",
  "chevron-down": "ChevronDown",
  "chevron-up": "ChevronUp",
  "badge-check": "BadgeCheck",
  "log-out": "LogOut",
  "credit-card": "CreditCard",
  "code-xml": "Code2",
  "circle-user": "CircleUser",
  "circle-alert": "CircleAlert",
  "circle-plus": "CirclePlus",
  "circle-minus": "CircleMinus",
  "circle-play": "CirclePlay",
  "circle-question-mark": "CircleHelp",
}

export type IconName = string

function Icon({
  name,
  size,
  label,
  flip,
  className,
  style,
  ...props
}: Omit<React.ComponentProps<"svg">, "name" | "children" | "viewBox"> & {
  name: IconName | (string & {})
  size?: number
  tone?: string
  accent?: string
  seed?: string | number
  label?: string
  flip?: boolean | "x" | "y"
  weight?: number
}) {
  const iconKey = OVERRIDES[name] ?? toPascalCase(name)
  const LucideIcon = (Lucide as Record<string, unknown>)[iconKey] as
    | React.ComponentType<{
        size?: number
        className?: string
        style?: React.CSSProperties
        "aria-label"?: string
        "aria-hidden"?: string | boolean
        strokeWidth?: number
        [k: string]: unknown
      }>
    | undefined

  const flipClass =
    flip === true || flip === "x"
      ? "-scale-x-100"
      : flip === "y"
        ? "-scale-y-100"
        : undefined

  if (!LucideIcon) {
    // Unknown icon: render an invisible placeholder so layout stays intact
    return (
      <svg
        aria-hidden={label ? undefined : true}
        aria-label={label}
        width={size ?? "1em"}
        height={size ?? "1em"}
        viewBox="0 0 24 24"
        className={cn("shrink-0 pointer-events-none", flipClass, className)}
        style={style}
        {...props}
      />
    )
  }

  return (
    <LucideIcon
      size={size ?? 16}
      aria-label={label}
      aria-hidden={label ? undefined : true}
      className={cn("shrink-0 pointer-events-none", flipClass, className)}
      style={style}
      strokeWidth={1.75}
      {...props}
    />
  )
}

export { Icon }
