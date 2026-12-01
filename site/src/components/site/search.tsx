"use client"

import { useRouter } from "next/navigation"
import * as React from "react"

import { Button } from "@/components/ui/button"
import { CommandDialog, CommandEmpty, CommandGroup, CommandInput, CommandItem, CommandList, CommandLoading } from "@/components/ui/command"
import { Icon } from "@/components/ui/icon"
import { Kbd } from "@/components/ui/kbd"
import { track, EVENTS } from "@/lib/analytics"

// Pagefind builds its index into out/pagefind after `next build` (see package.json "postbuild").
// It is loaded at runtime, so it does not exist under `next dev`.
interface PagefindResult {
  url: string
  meta: { title?: string }
  excerpt: string
}
interface Pagefind {
  search: (q: string) => Promise<{ results: { data: () => Promise<PagefindResult> }[] }>
}

const BASE = process.env.NEXT_PUBLIC_BASE_PATH || ""
let pagefindPromise: Promise<Pagefind | null> | null = null

function loadPagefind(): Promise<Pagefind | null> {
  if (!pagefindPromise) {
    // Indirect import keeps the bundler from trying to resolve a file that only exists after build.
    const importer = new Function("p", "return import(p)") as (p: string) => Promise<Pagefind>
    pagefindPromise = importer(`${BASE}/pagefind/pagefind.js`).catch(() => null)
  }
  return pagefindPromise
}

function stripBase(url: string) {
  return BASE && url.startsWith(BASE) ? url.slice(BASE.length) || "/" : url
}

export function SearchButton() {
  const [open, setOpen] = React.useState(false)
  const [query, setQuery] = React.useState("")
  const [results, setResults] = React.useState<PagefindResult[]>([])
  const [state, setState] = React.useState<"idle" | "loading" | "ready" | "unavailable">("idle")
  const router = useRouter()

  React.useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if (e.key.toLowerCase() === "k" && (e.metaKey || e.ctrlKey)) {
        e.preventDefault()
        setOpen((o) => !o)
      }
    }
    window.addEventListener("keydown", onKey)
    return () => window.removeEventListener("keydown", onKey)
  }, [])

  // Search runs from the input's change handler (not an effect), debounced by 150 ms.
  const timer = React.useRef<number | undefined>(undefined)
  const latest = React.useRef("")
  const onQuery = (value: string) => {
    setQuery(value)
    window.clearTimeout(timer.current)
    const q = value.trim()
    latest.current = q
    if (!q) {
      setResults([])
      setState("idle")
      return
    }
    setState("loading")
    timer.current = window.setTimeout(async () => {
      const pf = await loadPagefind()
      if (latest.current !== q) return
      if (!pf) {
        setState("unavailable")
        return
      }
      const res = await pf.search(q)
      const data = await Promise.all(res.results.slice(0, 8).map((r) => r.data()))
      if (latest.current !== q) return
      setResults(data)
      setState("ready")
      track(EVENTS.SEARCH_PERFORMED, { query_length: q.length, result_count: data.length })
    }, 150)
  }

  // Track search_opened whenever the dialog opens
  React.useEffect(() => {
    if (open) track(EVENTS.SEARCH_OPENED)
  }, [open])

  return (
    <>
      <Button variant="outline" size="sm" onClick={() => setOpen(true)} aria-label="Search the site">
        <Icon name="search" />
        <span className="hidden sm:inline">Search</span>
        <Kbd className="hidden sm:inline-flex">Ctrl K</Kbd>
      </Button>
      <CommandDialog
        open={open}
        onOpenChange={setOpen}
        title="Search"
        description="Search modules and resources"
        commandProps={{ shouldFilter: false }}
      >
        <CommandInput placeholder="Search modules, tools, resources..." value={query} onValueChange={onQuery} />
        <CommandList>
          {state === "loading" && <CommandLoading>Searching...</CommandLoading>}
          {state === "unavailable" && (
            <CommandEmpty>Search works on the built site (npm run build, then npm run serve).</CommandEmpty>
          )}
          {state === "ready" && results.length === 0 && <CommandEmpty>Nothing found for “{query}”.</CommandEmpty>}
          {results.length > 0 && (
            <CommandGroup heading="Pages">
              {results.map((r) => (
                <CommandItem
                  key={r.url}
                  value={r.url}
                  onSelect={() => {
                    setOpen(false)
                    router.push(stripBase(r.url))
                  }}
                >
                  <div className="flex flex-col">
                    <span className="font-bold">{r.meta.title ?? r.url}</span>
                    {/* Pagefind returns its excerpt as escaped HTML with <mark> around matches. */}
                    <span className="text-sm text-pencil-text" dangerouslySetInnerHTML={{ __html: r.excerpt }} />
                  </div>
                </CommandItem>
              ))}
            </CommandGroup>
          )}
        </CommandList>
      </CommandDialog>
    </>
  )
}
