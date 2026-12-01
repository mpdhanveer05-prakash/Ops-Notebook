"use client"

// Looseleaf ink runtime removed. All hooks are no-ops; components retain their
// base Tailwind/CSS-variable styling. The --ll-* colour tokens remain in globals.css.

import * as React from "react"

// ── Context ──────────────────────────────────────────────────────────────────

export const InkContext = React.createContext<Record<string, unknown>>({
  scope: {},
  hasProvider: false,
  density: "comfortable",
  dir: "ltr",
  motion: "system",
  tier: "lo",
})

export const DEFAULT_INK_CONTEXT: Record<string, unknown> = {
  scope: {},
  hasProvider: false,
  density: "comfortable",
  dir: "ltr",
  motion: "system",
  tier: "lo",
}

export const IconSizeContext = React.createContext<number | undefined>(undefined)

// ── Hooks ─────────────────────────────────────────────────────────────────────

export function useIconSize(): number | undefined {
  return React.useContext(IconSizeContext)
}

export function useInkContext(): Record<string, unknown> {
  return React.useContext(InkContext)
}

export function useInk<T extends HTMLElement = HTMLElement>(_opts?: unknown): {
  hostRef: React.RefObject<T | null>
  hostProps: Record<string, unknown>
  node: null
} {
  const hostRef = React.useRef<T | null>(null)
  return { hostRef, hostProps: {}, node: null }
}

export function useInkCore<T extends HTMLElement = HTMLElement>(_opts?: unknown): {
  hostRef: React.RefObject<T | null>
  node: null
} {
  const hostRef = React.useRef<T | null>(null)
  return { hostRef, node: null }
}

export function useMergedRef<T>(
  ...refs: Array<React.Ref<T> | undefined | null>
): React.RefCallback<T> {
  // eslint-disable-next-line react-hooks/exhaustive-deps
  return React.useCallback((node: T | null) => {
    for (const ref of refs) {
      if (!ref) continue
      if (typeof ref === "function") ref(node)
      else (ref as React.MutableRefObject<T | null>).current = node
    }
  // eslint-disable-next-line react-hooks/exhaustive-deps
  }, refs)
}

export function mergeRefs<T>(
  ...refs: Array<React.Ref<T> | undefined | null>
): React.RefCallback<T> {
  return (node: T | null) => {
    for (const ref of refs) {
      if (!ref) continue
      if (typeof ref === "function") ref(node)
      else (ref as React.MutableRefObject<T | null>).current = node
    }
  }
}

export function useInkSeed(_seed?: string | number): number {
  return 0
}

export function useInkTier(): string {
  return "lo"
}

export function useDensity(): string {
  return "comfortable"
}

export function useInkScope(): Record<string, string> {
  return {}
}

export function useInkBox(): null {
  return null
}

export function useInkKnobs(): Record<string, unknown> {
  return {}
}

export function useEnsureInkDefs(): void {
  // no-op
}

// ── Components ────────────────────────────────────────────────────────────────

export function InkDefs(_props?: unknown): null {
  return null
}

export function InkTiles(_props?: unknown): null {
  return null
}

export function Ink(_props?: unknown): null {
  return null
}

export function InkSvg(_props?: unknown): null {
  return null
}

export interface InkProviderProps {
  density?: string
  tier?: string
  motion?: string
  theme?: string
  dir?: string
  knobs?: unknown
  textures?: boolean | readonly string[]
  defs?: boolean
  patterns?: boolean | readonly string[]
  children?: React.ReactNode
}

export function InkProvider({ density, children }: InkProviderProps): React.ReactElement {
  return React.createElement("div", { "data-density": density, style: { display: "contents" } }, children)
}

// ── Utilities / cache stubs ───────────────────────────────────────────────────

export function ensureInkDefs(): void { /* no-op */ }
export function ensureInkFonts(): void { /* no-op */ }
export function frameKey(): string { return "" }
export function frameSvg(): string { return "" }
export const inkCache = new Map<string, unknown>()
export function inkFrame(): null { return null }
export const INK_LAYER_ORDER: string[] = []
export function bucketBox(): null { return null }

// ── Type exports (compile-time only) ─────────────────────────────────────────

export type InkContextValue = Record<string, unknown>
export type InkHostProps = Record<string, unknown>
export type InkScopeProps = Record<string, string>
export type UseInkCore = unknown
export type UseInkOptions = unknown
export type UseInkResult<T extends HTMLElement = HTMLElement> = {
  hostRef: React.RefObject<T | null>
  hostProps: Record<string, unknown>
  node: null
}
export type Frame = unknown
export type FrameRequest = unknown
