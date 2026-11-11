"use client"

// Learner progress, kept only in this browser (localStorage). Nothing is sent to a server.
// Every storage access is wrapped: the site must work when storage is blocked or empty.
import { useSyncExternalStore } from "react"

const KEY = "progress.v1"

export interface ProgressState {
  version: 1
  updatedAt: string
  /** keyed by stable resource key, never by display ID */
  resources: Record<string, { done: boolean; at: string }>
  modules: Record<string, { checkpoints: boolean[]; at: string }>
  /** keyed by curriculum lesson ID, e.g. C01-L07 */
  lessons: Record<string, { done: boolean; at: string }>
}

const empty = (): ProgressState => ({ version: 1, updatedAt: new Date(0).toISOString(), resources: {}, modules: {}, lessons: {} })

let state: ProgressState = empty()
let loaded = false
const listeners = new Set<() => void>()

function load() {
  if (loaded || typeof window === "undefined") return
  loaded = true
  try {
    const raw = window.localStorage.getItem(KEY)
    if (raw) {
      const parsed = JSON.parse(raw) as Partial<ProgressState>
      if (parsed && parsed.version === 1) state = { ...empty(), ...parsed } as ProgressState
    }
  } catch {
    // storage unavailable or corrupt: start empty
  }
}

function save() {
  try {
    window.localStorage.setItem(KEY, JSON.stringify(state))
  } catch {
    // ignore: progress just won't persist in this browser
  }
}

function set(next: ProgressState) {
  state = next
  save()
  listeners.forEach((l) => l())
}

function subscribe(l: () => void) {
  load()
  listeners.add(l)
  const onStorage = (e: StorageEvent) => {
    if (e.key === KEY) {
      loaded = false
      load()
      l()
    }
  }
  window.addEventListener("storage", onStorage)
  return () => {
    listeners.delete(l)
    window.removeEventListener("storage", onStorage)
  }
}

const serverSnapshot = empty()

export function useProgress(): ProgressState {
  return useSyncExternalStore(
    subscribe,
    () => {
      load()
      return state
    },
    () => serverSnapshot
  )
}

export function setResourceDone(key: string, done: boolean) {
  const at = new Date().toISOString()
  set({ ...state, updatedAt: at, resources: { ...state.resources, [key]: { done, at } } })
}

export function setLessonDone(id: string, done: boolean) {
  const at = new Date().toISOString()
  set({ ...state, updatedAt: at, lessons: { ...state.lessons, [id]: { done, at } } })
}

export function countLessonsDone(p: ProgressState, ids: readonly string[]) {
  let n = 0
  for (const id of ids) if (p.lessons?.[id]?.done) n++
  return n
}

export function setCheckpoint(moduleId: string, index: number, value: boolean, total = 5) {
  const at = new Date().toISOString()
  const cur = state.modules[moduleId]?.checkpoints ?? Array(total).fill(false)
  const checkpoints = cur.slice()
  checkpoints[index] = value
  set({ ...state, updatedAt: at, modules: { ...state.modules, [moduleId]: { checkpoints, at } } })
}

export function countDone(p: ProgressState, keys: readonly string[]) {
  let n = 0
  for (const k of keys) if (p.resources[k]?.done) n++
  return n
}

/** Merge an imported sync file: union of entries, newest timestamp wins per item. */
export function mergeProgress(a: ProgressState, b: ProgressState): ProgressState {
  const newer = <T extends { at: string }>(x?: T, y?: T) => (!x ? y : !y ? x : x.at >= y.at ? x : y)
  const resources: ProgressState["resources"] = {}
  for (const k of new Set([...Object.keys(a.resources), ...Object.keys(b.resources)])) resources[k] = newer(a.resources[k], b.resources[k])!
  const modules: ProgressState["modules"] = {}
  for (const k of new Set([...Object.keys(a.modules), ...Object.keys(b.modules)])) modules[k] = newer(a.modules[k], b.modules[k])!
  const lessons: ProgressState["lessons"] = {}
  for (const k of new Set([...Object.keys(a.lessons || {}), ...Object.keys(b.lessons || {})])) lessons[k] = newer(a.lessons?.[k], b.lessons?.[k])!
  return { version: 1, updatedAt: a.updatedAt >= b.updatedAt ? a.updatedAt : b.updatedAt, resources, modules, lessons }
}

export function exportProgress(): string {
  load()
  return JSON.stringify(state, null, 1)
}

export function importProgress(json: string) {
  const parsed = JSON.parse(json) as ProgressState
  if (!parsed || parsed.version !== 1 || typeof parsed.resources !== "object") throw new Error("Not a progress sync file")
  load()
  set(mergeProgress(state, { ...empty(), ...parsed }))
}

export function resetProgress() {
  set(empty())
}
