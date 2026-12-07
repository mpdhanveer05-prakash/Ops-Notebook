"use client"

import Link from "next/link"
import * as React from "react"

import { Button } from "@/components/ui/button"
import { Empty, EmptyDescription, EmptyHeader, EmptyTitle } from "@/components/ui/empty"
import { Icon } from "@/components/ui/icon"
import { InputGroup, InputGroupAddon, InputGroupInput } from "@/components/ui/input-group"
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select"
import { Switch } from "@/components/ui/switch"
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from "@/components/ui/table"
import { ToggleGroup, ToggleGroupItem } from "@/components/ui/toggle-group"
import { DoneCheckbox } from "@/components/site/progress-controls"
import type { CatalogRow } from "@/lib/data"
import { useProgress } from "@/lib/progress"

const LEVELS = ["Beginner", "Beginner-Intermediate", "Intermediate", "Intermediate-Advanced", "Advanced", "All levels"]
const ALL = "all"

interface Filters {
  q: string
  module: string
  level: string
  nature: string
  free: boolean
  labs: boolean
  done: string
}

function readFilters(sp: URLSearchParams): Filters {
  return {
    q: sp.get("q") ?? "",
    module: sp.get("module") ?? ALL,
    level: sp.get("level") ?? ALL,
    nature: sp.get("nature") ?? ALL,
    free: sp.get("free") === "1",
    labs: sp.get("labs") === "1",
    done: sp.get("done") ?? ALL,
  }
}

export function CatalogTable({
  rows,
  moduleNames,
  moduleSlugs,
}: {
  rows: CatalogRow[]
  moduleNames: Record<string, string>
  moduleSlugs: Record<string, string>
}) {
  const [f, setF] = React.useState<Filters>(() => readFilters(new URLSearchParams()))
  const progress = useProgress()

  // Read initial filters from URL after mount (safe from hydration mismatches).
  React.useEffect(() => {
    // eslint-disable-next-line react-hooks/set-state-in-effect
    setF(readFilters(new URLSearchParams(window.location.search)))
  }, [])

  // Keep filters in the URL so a filtered view can be shared.
  const update = (patch: Partial<Filters>) => {
    const next = { ...f, ...patch }
    setF(next)
    const p = new URLSearchParams()
    if (next.q) p.set("q", next.q)
    if (next.module !== ALL) p.set("module", next.module)
    if (next.level !== ALL) p.set("level", next.level)
    if (next.nature !== ALL) p.set("nature", next.nature)
    if (next.free) p.set("free", "1")
    if (next.labs) p.set("labs", "1")
    if (next.done !== ALL) p.set("done", next.done)
    const qs = p.toString()
    window.history.replaceState(null, "", qs ? `${window.location.pathname}?${qs}` : window.location.pathname)
  }

  const q = f.q.trim().toLowerCase()
  const shown = rows.filter((r) => {
    if (f.module !== ALL && r.module !== f.module) return false
    if (f.level !== ALL && r.level !== f.level) return false
    if (f.nature !== ALL && r.nature !== f.nature) return false
    if (f.free && !r.free) return false
    if (f.labs && !r.handsOn) return false
    const isDone = !!progress.resources[r.key]?.done
    if (f.done === "done" && !isDone) return false
    if (f.done === "todo" && isDone) return false
    if (q && !`${r.name} ${r.publisher} ${r.tech} ${r.type}`.toLowerCase().includes(q)) return false
    return true
  })

  const modules = Object.keys(moduleNames).filter((m) => rows.some((r) => r.module === m))
  const filtered = shown.length !== rows.length

  return (
    <div className="grid gap-4">
      <div className="grid gap-3 md:grid-cols-[1fr_auto_auto]">
        <InputGroup>
          <InputGroupAddon>
            <Icon name="search" />
          </InputGroupAddon>
          <InputGroupInput
            aria-label="Search resources"
            placeholder="Search by name, publisher or technology"
            value={f.q}
            onChange={(e) => update({ q: e.target.value })}
          />
        </InputGroup>
        <Select value={f.module} onValueChange={(v) => update({ module: v })}>
          <SelectTrigger aria-label="Module" className="md:w-56">
            <SelectValue placeholder="All modules" />
          </SelectTrigger>
          <SelectContent>
            <SelectItem value={ALL}>All modules</SelectItem>
            {modules.map((m) => (
              <SelectItem key={m} value={m}>
                {m} {moduleNames[m]}
              </SelectItem>
            ))}
          </SelectContent>
        </Select>
        <Select value={f.level} onValueChange={(v) => update({ level: v })}>
          <SelectTrigger aria-label="Level" className="md:w-48">
            <SelectValue placeholder="All levels" />
          </SelectTrigger>
          <SelectContent>
            <SelectItem value={ALL}>Any level</SelectItem>
            {LEVELS.map((l) => (
              <SelectItem key={l} value={l}>
                {l}
              </SelectItem>
            ))}
          </SelectContent>
        </Select>
      </div>
      <div className="flex flex-wrap items-center gap-x-6 gap-y-3">
        <ToggleGroup type="single" value={f.nature} onValueChange={(v) => update({ nature: v || ALL })} aria-label="Theory or practice">
          <ToggleGroupItem value={ALL}>All</ToggleGroupItem>
          <ToggleGroupItem value="Theoretical">Theory</ToggleGroupItem>
          <ToggleGroupItem value="Practical">Practice</ToggleGroupItem>
          <ToggleGroupItem value="Combined">Both</ToggleGroupItem>
        </ToggleGroup>
        <label className="flex items-center gap-2 font-hand">
          <Switch checked={f.free} onCheckedChange={(c) => update({ free: c })} />
          Free only
        </label>
        <label className="flex items-center gap-2 font-hand">
          <Switch checked={f.labs} onCheckedChange={(c) => update({ labs: c })} />
          Hands-on
        </label>
        <ToggleGroup type="single" value={f.done} onValueChange={(v) => update({ done: v || ALL })} aria-label="Progress">
          <ToggleGroupItem value={ALL}>Any</ToggleGroupItem>
          <ToggleGroupItem value="todo">Not done</ToggleGroupItem>
          <ToggleGroupItem value="done">Done</ToggleGroupItem>
        </ToggleGroup>
      </div>
      <div className="flex items-center justify-between gap-3">
        <p className="font-hand" role="status" aria-live="polite">
          Showing {shown.length} of {rows.length} resources
        </p>
        {filtered && (
          <Button
            variant="ghost"
            size="sm"
            onClick={() => update({ q: "", module: ALL, level: ALL, nature: ALL, free: false, labs: false, done: ALL })}
          >
            Clear filters
          </Button>
        )}
      </div>

      {shown.length === 0 ? (
        <Empty>
          <EmptyHeader>
            <EmptyTitle>No resources match</EmptyTitle>
            <EmptyDescription>Try a broader search or clear the filters.</EmptyDescription>
          </EmptyHeader>
        </Empty>
      ) : (
        <div className="overflow-x-auto">
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead className="w-10">
                  <span className="sr-only">Done</span>
                </TableHead>
                <TableHead>ID</TableHead>
                <TableHead>Resource</TableHead>
                <TableHead className="hidden md:table-cell">Type</TableHead>
                <TableHead className="hidden sm:table-cell">Level</TableHead>
                <TableHead className="hidden lg:table-cell">Nature</TableHead>
                <TableHead className="hidden md:table-cell">Cost</TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              {shown.map((r) => (
                <TableRow key={r.key}>
                  <TableCell>
                    <DoneCheckbox resourceKey={r.key} name={r.name} />
                  </TableCell>
                  <TableCell className="font-mono text-xs whitespace-nowrap">
                    <Link href={`/modules/${moduleSlugs[r.module]}/`} className="hover:underline">
                      {r.id}
                    </Link>
                  </TableCell>
                  <TableCell className="min-w-56">
                    <a href={r.url} target="_blank" rel="noopener noreferrer" className="text-link hover:text-link-hover hover:underline">
                      {r.name}
                      <span className="sr-only"> (opens in a new tab)</span>
                    </a>
                    <div className="text-sm text-pencil-text">{r.publisher}</div>
                  </TableCell>
                  <TableCell className="hidden md:table-cell">{r.type}</TableCell>
                  <TableCell className="hidden sm:table-cell">{r.level}</TableCell>
                  <TableCell className="hidden lg:table-cell">{r.nature}</TableCell>
                  <TableCell className="hidden md:table-cell">{r.cost}</TableCell>
                </TableRow>
              ))}
            </TableBody>
          </Table>
        </div>
      )}
    </div>
  )
}
