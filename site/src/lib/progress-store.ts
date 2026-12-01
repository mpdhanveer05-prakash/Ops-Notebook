"use client"

// Engagement-layer store: extends the base progress.v1 schema with
// study-log (daily activity) and weekly-plan fields. All data stays in
// this browser; nothing is sent to a server.
//
// Storage key: "progress.v2"
// Source-of-truth for lesson/resource done state remains progress.v1
// (read via the existing useProgress hook). This module only manages the
// new fields so existing code continues to work unchanged.

import { useSyncExternalStore } from "react"

const KEY = "progress.v2"

export type ISODate = string // "2026-12-01" – learner's LOCAL date

export interface DayLog {
  m: number  // minutes of active study
  l: number  // lessons completed
  r: number  // recalls (reserved; always 0 for now)
}

export interface WeekPlan {
  days: [0|1,0|1,0|1,0|1,0|1,0|1,0|1] // Mon=0…Sun=6
  min: 15|30|45|60
  path: string // path slug
  since: ISODate
}

export interface EngageState {
  v: 2
  log: Record<ISODate, DayLog>
  plan: WeekPlan | null
}

// ── Helpers ──────────────────────────────────────────────────────────

export function localISO(d = new Date()): ISODate {
  return `${d.getFullYear()}-${String(d.getMonth()+1).padStart(2,'0')}-${String(d.getDate()).padStart(2,'0')}`
}

export function mondayOf(d: Date): Date {
  const x = new Date(d)
  x.setHours(0,0,0,0)
  x.setDate(x.getDate() - ((x.getDay()+6)%7))
  return x
}

export const MON = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec']
export const DAY = ['Mon','Tue','Wed','Thu','Fri','Sat','Sun']
export const fmtDM = (d: Date) => `${d.getDate()} ${MON[d.getMonth()]}`
export const isActive = (e?: DayLog): boolean => !!e && (e.m > 0 || e.l > 0 || e.r >= 5)

export function fmtHours(min: number): string {
  const h = +(min/60).toFixed(2)
  return `${h} h`
}

function pruneLog(log: Record<ISODate, DayLog>): Record<ISODate, DayLog> {
  const cutoff = new Date()
  cutoff.setDate(cutoff.getDate() - 400)
  const cutISO = localISO(cutoff)
  const result: Record<ISODate, DayLog> = {}
  for (const [k,v] of Object.entries(log)) {
    if (k >= cutISO) result[k] = v
  }
  return result
}

function empty(): EngageState {
  return { v: 2, log: {}, plan: null }
}

// ── Store ─────────────────────────────────────────────────────────────

let state: EngageState = empty()
let loaded = false
let saveTimer: ReturnType<typeof setTimeout> | null = null
const listeners = new Set<() => void>()

function load() {
  if (loaded || typeof window === "undefined") return
  loaded = true
  try {
    const raw = window.localStorage.getItem(KEY)
    if (raw) {
      const parsed = JSON.parse(raw) as Partial<EngageState>
      if (parsed && parsed.v === 2) {
        state = { ...empty(), ...parsed }
        state.log = pruneLog(state.log ?? {})
      }
    }
  } catch {
    // storage unavailable or corrupt
    console.warn("[progress-store] Could not read progress.v2; starting empty")
  }
}

function flush() {
  try {
    window.localStorage.setItem(KEY, JSON.stringify(state))
  } catch (e: unknown) {
    if (e instanceof DOMException && e.name === "QuotaExceededError") {
      state = { ...state, log: pruneLog(state.log) }
      try { window.localStorage.setItem(KEY, JSON.stringify(state)) } catch { /* give up */ }
    }
  }
}

function scheduleSave() {
  if (saveTimer) clearTimeout(saveTimer)
  saveTimer = setTimeout(flush, 300)
}

function set(next: EngageState) {
  state = next
  scheduleSave()
  listeners.forEach(l => l())
}

function subscribe(l: () => void) {
  load()
  listeners.add(l)
  const onStorage = (e: StorageEvent) => {
    if (e.key === KEY) { loaded = false; load(); l() }
  }
  const onPageHide = () => { if (saveTimer) { clearTimeout(saveTimer); flush() } }
  window.addEventListener("storage", onStorage)
  window.addEventListener("pagehide", onPageHide)
  return () => {
    listeners.delete(l)
    window.removeEventListener("storage", onStorage)
    window.removeEventListener("pagehide", onPageHide)
  }
}

const serverSnapshot = empty()

export function useEngageStore(): EngageState {
  return useSyncExternalStore(
    subscribe,
    () => { load(); return state },
    () => serverSnapshot
  )
}

// ── Writers ───────────────────────────────────────────────────────────

const MAX_MIN_PER_DAY = 240

export function logMinute() {
  load()
  const today = localISO()
  const cur = state.log[today] ?? { m: 0, l: 0, r: 0 }
  if (cur.m >= MAX_MIN_PER_DAY) return
  set({ ...state, log: { ...state.log, [today]: { ...cur, m: cur.m + 1 } } })
}

export function logLessonDone() {
  load()
  const today = localISO()
  const cur = state.log[today] ?? { m: 0, l: 0, r: 0 }
  set({ ...state, log: { ...state.log, [today]: { ...cur, l: cur.l + 1 } } })
}

export function savePlan(plan: WeekPlan) {
  load()
  set({ ...state, plan })
}

export function clearPlan() {
  load()
  set({ ...state, plan: null })
}

// ── Heatmap ───────────────────────────────────────────────────────────

export interface HeatDay {
  date: Date
  iso: ISODate
  m: number
  l: number
  r: number
}

export function buildHeatWeeks(log: Record<ISODate, DayLog>, today = new Date()): (HeatDay | null)[][] {
  const start = mondayOf(today)
  start.setDate(start.getDate() - 175)
  return Array.from({ length: 26 }, (_, w) =>
    Array.from({ length: 7 }, (_, d) => {
      const dt = new Date(start)
      dt.setDate(start.getDate() + w*7 + d)
      if (dt > today) return null
      const e = log[localISO(dt)] ?? { m: 0, l: 0, r: 0 }
      return { date: dt, iso: localISO(dt), ...e }
    })
  )
}

export type HeatMetric = "min" | "les" | "rec"

const THRESHOLDS: Record<HeatMetric, [number,number,number,number]> = {
  min: [1,20,40,60],
  les: [1,2,3,4],
  rec: [1,5,10,18],
}

export function heatLevel(v: number, metric: HeatMetric): 0|1|2|3|4 {
  const [t0,t1,t2,t3] = THRESHOLDS[metric]
  return v < t0 ? 0 : v < t1 ? 1 : v < t2 ? 2 : v < t3 ? 3 : 4
}

// ── Steady Weeks ──────────────────────────────────────────────────────

export type WeekState = "steady" | "rest" | "miss"

export function buildSteadyWeeks(log: Record<ISODate, DayLog>, today = new Date()): {
  states: WeekState[]
  run: number
  restWeekDate: Date | null
} {
  const start = mondayOf(today)
  start.setDate(start.getDate() - 175)

  let tokens = 1
  const states: WeekState[] = []
  let restWeekDate: Date | null = null

  for (let w = 0; w < 25; w++) {
    const days: (HeatDay | null)[] = Array.from({ length: 7 }, (_, d) => {
      const dt = new Date(start)
      dt.setDate(start.getDate() + w*7 + d)
      if (dt > today) return null
      const e = log[localISO(dt)]
      return e ? { date: dt, iso: localISO(dt), ...e } : { date: dt, iso: localISO(dt), m: 0, l: 0, r: 0 }
    })
    const activeDays = days.filter(d => d && isActive(d)).length
    let st: WeekState
    if (activeDays >= 3) {
      st = "steady"
    } else if (tokens > 0) {
      st = "rest"
      tokens--
      if (!restWeekDate) {
        const weekMon = new Date(start)
        weekMon.setDate(start.getDate() + w*7)
        restWeekDate = weekMon
      }
    } else {
      st = "miss"
    }
    states.push(st)
    if (w % 4 === 3) tokens = Math.min(1, tokens + 1)
  }

  let run = 0
  for (let w = 24; w >= 0 && states[w] !== "miss"; w--) run++

  return { states, run, restWeekDate }
}

// ── Forecast ──────────────────────────────────────────────────────────

export function computeFinishDate(remainingMin: number, weekly: number, today = new Date()): Date | null {
  if (weekly === 0 || remainingMin <= 0) return null
  const weeksNeeded = Math.ceil(remainingMin / weekly)
  const result = new Date(today)
  result.setDate(result.getDate() + weeksNeeded * 7)
  return result
}

export function fmtFinishDate(d: Date, today = new Date()): string {
  const thisYear = today.getFullYear()
  const str = fmtDM(d)
  return d.getFullYear() !== thisYear ? `${str} ${d.getFullYear()}` : str
}
