"use client"

import Link from "next/link"
import { usePathname } from "next/navigation"
import * as React from "react"

function useScrollToTop() {
  const pathname = usePathname()
  const isHistoryNav = React.useRef(false)

  React.useEffect(() => {
    const mark = () => { isHistoryNav.current = true }
    window.addEventListener("popstate", mark)
    return () => window.removeEventListener("popstate", mark)
  }, [])

  React.useEffect(() => {
    if (isHistoryNav.current) { isHistoryNav.current = false; return }
    if (window.location.hash) return
    window.scrollTo({ top: 0, behavior: "instant" })
  }, [pathname])
}

import { SearchButton } from "@/components/site/search"
import { NAV, SITE } from "@/lib/site"
import { type Theme, updateSettings, useSettings } from "@/lib/settings"
import { cn } from "@/lib/utils"
import { CompactDragDial } from "@/components/site/compact-drag-dial"
import { ExpandedDragDialModal } from "@/components/site/expanded-drag-dial-modal"

export interface ShellModule { id: string; title: string; href: string; ids: string[]; kind: "lessons" | "resources" }
export interface ShellZone { id: string; title: string; modules: ShellModule[] }

function OpsLogo() {
  return (
    <span
      aria-hidden="true"
      style={{
        display: "inline-flex",
        alignItems: "center",
        justifyContent: "center",
        width: 28,
        height: 28,
        borderRadius: 5,
        background: "var(--ll-ink)",
        color: "var(--ll-desk)",
        fontFamily: "var(--font-mono)",
        fontSize: 12,
        fontWeight: 600,
        letterSpacing: "-0.02em",
        flexShrink: 0,
        userSelect: "none",
      }}
    >
      ON
    </span>
  )
}

function ThemeToggle() {
  const { theme } = useSettings()
  const isDark = theme === "night"
  const toggle = () => updateSettings({ theme: isDark ? "notebook" : "night" } as { theme: Theme })
  return (
    <button
      onClick={toggle}
      aria-label={isDark ? "Switch to light theme" : "Switch to dark theme"}
      style={{
        display: "inline-flex",
        alignItems: "center",
        gap: "0.3rem",
        height: 36,
        padding: "0 10px",
        border: "1px solid var(--ll-pencil-mark)",
        borderRadius: 6,
        background: "transparent",
        cursor: "pointer",
        fontFamily: "var(--font-mono)",
        fontSize: 12.5,
        fontWeight: 500,
        color: "var(--ll-ink-soft)",
        letterSpacing: "0.01em",
        flexShrink: 0,
      }}
    >
      <span aria-hidden="true">{isDark ? "◑" : "◐"}</span>
      {isDark ? "Dark" : "Light"}
    </button>
  )
}

function SiteHeader() {
  const pathname = usePathname() || "/"
  const norm = (p: string) => (p.endsWith("/") ? p : `${p}/`)
  const current = norm(pathname)

  return (
    <header
      data-slot="site-header"
      style={{
        position: "sticky",
        top: 0,
        zIndex: 40,
        height: 56,
        background: "var(--ll-desk)",
        borderBottom: "1px solid var(--ll-pencil-mark)",
        display: "flex",
        alignItems: "center",
        width: "100%",
      }}
    >
      <div
        style={{
          display: "flex",
          alignItems: "center",
          gap: 12,
          width: "100%",
          maxWidth: 1320,
          margin: "0 auto",
          padding: "0 20px",
        }}
      >
        {/* Left: Logo + nav */}
        <div style={{ display: "flex", alignItems: "center", gap: 12, flex: 1, minWidth: 0 }}>
          <Link
            href="/"
            style={{ display: "flex", alignItems: "center", gap: 8, textDecoration: "none", flexShrink: 0, marginRight: 4 }}
            className="rounded-sm outline-offset-2 focus-visible:outline-2 focus-visible:outline-focus"
          >
            <OpsLogo />
            <span
              style={{
                fontFamily: "var(--font-serif)",
                fontWeight: 600,
                fontSize: 19,
                color: "var(--ll-ink)",
                letterSpacing: "-0.01em",
              }}
            >
              {SITE.name}
            </span>
          </Link>

          <nav aria-label="Site" style={{ display: "flex", alignItems: "stretch", height: 56 }}>
            {NAV.map((n) => {
              const active = current === norm(n.href) || current.startsWith(norm(n.href))
              return (
                <Link
                  key={n.href}
                  href={n.href}
                  style={{
                    display: "flex",
                    alignItems: "center",
                    padding: "0 12px",
                    fontFamily: "var(--font-text)",
                    fontSize: 14,
                    fontWeight: 500,
                    color: active ? "var(--ll-ink)" : "var(--ll-ink-soft)",
                    textDecoration: "none",
                    boxShadow: active ? "inset 0 -2px 0 var(--ll-marker)" : "none",
                    transition: "color 0.1s",
                  }}
                  onMouseEnter={e => { if (!active) (e.currentTarget as HTMLElement).style.color = "var(--ll-ink)" }}
                  onMouseLeave={e => { if (!active) (e.currentTarget as HTMLElement).style.color = "var(--ll-ink-soft)" }}
                >
                  {n.label}
                </Link>
              )
            })}
          </nav>
        </div>

        {/* Center: Drag Dial */}
        <CompactDragDial />

        {/* Right: Actions */}
        <div style={{ display: "flex", alignItems: "center", gap: 8, flex: 1, justifyContent: "flex-end" }}>
          <SearchButton />
          <ThemeToggle />
        </div>
      </div>
    </header>
  )
}

export function AppShell({ children }: { zones?: ShellZone[]; children: React.ReactNode }) {
  useScrollToTop()
  return (
    <div>
      <a
        href="#main"
        className="skip-link"
        style={{ fontFamily: "var(--font-text)", position: "absolute" }}
      >
        Skip to content
      </a>
      <SiteHeader />
      <ExpandedDragDialModal />
      <main
        id="main"
        tabIndex={-1}
        style={{ outline: "none", minHeight: "calc(100svh - 56px)" }}
        data-pagefind-body
      >
        {children}
      </main>
    </div>
  )
}
