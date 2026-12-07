"use client"

// Per-browser display settings: theme (light "notebook" / dark "night") and Looseleaf density.
import { useSyncExternalStore } from "react"

export type Theme = "system" | "notebook" | "night"
export type DensityChoice = "auto" | "calm"

export interface Settings {
  theme: Theme
  density: DensityChoice
  analyticsEnabled: boolean
}

const KEY = "settings.v1"
const DEFAULTS: Settings = { theme: "system", density: "auto", analyticsEnabled: false }
let state: Settings = DEFAULTS
let loaded = false
const listeners = new Set<() => void>()

function load() {
  if (loaded || typeof window === "undefined") return
  loaded = true
  try {
    const raw = window.localStorage.getItem(KEY)
    if (raw) state = { ...DEFAULTS, ...(JSON.parse(raw) as Partial<Settings>) }
  } catch {
    // keep defaults
  }
}

export function applyTheme(theme: Theme) {
  const dark = theme === "night" || (theme === "system" && window.matchMedia("(prefers-color-scheme: dark)").matches)
  document.documentElement.setAttribute("data-theme", dark ? "night" : "notebook")
}

export function useSettings(): Settings {
  return useSyncExternalStore(
    (l) => {
      load()
      listeners.add(l)
      return () => listeners.delete(l)
    },
    () => {
      load()
      return state
    },
    () => DEFAULTS
  )
}

export function updateSettings(patch: Partial<Settings>) {
  load()
  state = { ...state, ...patch }
  try {
    window.localStorage.setItem(KEY, JSON.stringify(state))
  } catch {
    // not persisted
  }
  applyTheme(state.theme)
  listeners.forEach((l) => l())
}

/** Inline script run before paint so the page never flashes the wrong theme. */
export const themeInitScript = `(function(){try{var s=JSON.parse(localStorage.getItem(${JSON.stringify(KEY)})||"{}");var t=s.theme||"system";var d=t==="night"||(t==="system"&&matchMedia("(prefers-color-scheme: dark)").matches);document.documentElement.setAttribute("data-theme",d?"night":"notebook")}catch(e){document.documentElement.setAttribute("data-theme","notebook")}})()`
