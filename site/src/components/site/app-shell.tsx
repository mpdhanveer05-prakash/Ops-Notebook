"use client"

import Link from "next/link"
import { usePathname } from "next/navigation"
import * as React from "react"

import { SearchButton } from "@/components/site/search"
import { SettingsMenu } from "@/components/site/settings-menu"
import { NAV, SITE } from "@/lib/site"
import { cn } from "@/lib/utils"

export interface ShellModule {
  id: string
  title: string
  href: string
  ids: string[]
  kind: "lessons" | "resources"
}
export interface ShellZone {
  id: string
  title: string
  modules: ShellModule[]
}

function OpsLogo() {
  return (
    <span
      aria-hidden="true"
      className="inline-flex items-center justify-center rounded-sm text-xs font-bold tracking-tight leading-none select-none"
      style={{
        width: 28,
        height: 28,
        background: "var(--ll-marker)",
        color: "var(--ll-slip)",
        fontFamily: "var(--font-mono)",
        flexShrink: 0,
      }}
    >
      ON
    </span>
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
        zIndex: 50,
        height: "var(--header-height, 56px)",
        background: "var(--background)",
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
          gap: "0.5rem",
          width: "100%",
          maxWidth: 1320,
          margin: "0 auto",
          padding: "0 1rem",
        }}
      >
        {/* Logo + wordmark */}
        <Link
          href="/"
          className="flex items-center gap-2 rounded-sm outline-offset-2 focus-visible:outline-2 focus-visible:outline-focus"
          style={{ marginRight: "1rem", textDecoration: "none", flexShrink: 0 }}
        >
          <OpsLogo />
          <span
            style={{
              fontFamily: "var(--font-serif)",
              fontWeight: 600,
              fontSize: "1.0625rem",
              color: "var(--ll-ink)",
              letterSpacing: "-0.01em",
            }}
          >
            {SITE.name}
          </span>
        </Link>

        {/* Primary nav */}
        <nav aria-label="Site" style={{ display: "flex", alignItems: "center", gap: "0.125rem" }}>
          {NAV.map((n) => {
            const active = current === norm(n.href) || (n.href !== "/" && current.startsWith(norm(n.href)))
            return (
              <Link
                key={n.href}
                href={n.href}
                className={cn(
                  "rounded-sm px-3 py-1.5 text-sm font-medium transition-colors outline-offset-2 focus-visible:outline-2 focus-visible:outline-focus",
                  active
                    ? "bg-[var(--ll-paper-shade)] text-[var(--ll-ink)]"
                    : "text-[var(--ll-ink-soft)] hover:text-[var(--ll-ink)] hover:bg-[var(--ll-paper-shade)]"
                )}
              >
                {n.label}
              </Link>
            )
          })}
        </nav>

        {/* Spacer */}
        <div style={{ flex: 1 }} />

        {/* Actions */}
        <div style={{ display: "flex", alignItems: "center", gap: "0.25rem" }}>
          <SearchButton />
          <SettingsMenu />
        </div>
      </div>
    </header>
  )
}

export function AppShell({ children }: { zones?: ShellZone[]; children: React.ReactNode }) {
  return (
    <div style={{ ["--header-height" as string]: "56px" }}>
      <a
        href="#main"
        className="skip-link"
        style={{ fontFamily: "var(--font-text)", position: "absolute" }}
      >
        Skip to content
      </a>
      <SiteHeader />
      <main
        id="main"
        tabIndex={-1}
        style={{ outline: "none", minHeight: "calc(100svh - 56px)" }}
        data-pagefind-body
      >
        <div
          style={{
            maxWidth: 1080,
            margin: "0 auto",
            padding: "2rem 1rem",
            width: "100%",
            minWidth: 0,
          }}
        >
          {children}
        </div>
      </main>
    </div>
  )
}
