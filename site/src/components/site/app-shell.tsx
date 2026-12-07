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
import { SettingsMenu } from "@/components/site/settings-menu"
import { NAV, SITE } from "@/lib/site"
import { type Theme, updateSettings, useSettings } from "@/lib/settings"
import { track, EVENTS } from "@/lib/analytics"
import { cn } from "@/lib/utils"
import { CompactDragDial } from "@/components/site/compact-drag-dial"
import { ExpandedDragDialModal } from "@/components/site/expanded-drag-dial-modal"

export interface ShellModule { id: string; title: string; href: string; ids: string[]; kind: "lessons" | "resources" }
export interface ShellZone { id: string; title: string; modules: ShellModule[] }

function OpsLogo() {
  return (
    <>
      {/* eslint-disable-next-line @next/next/no-img-element */}
      <img src="/mark-ink.svg"     className="logo-mark-ink"     alt="" aria-hidden="true" width={28} height={28} style={{ width: 28, height: 28, flexShrink: 0 }} />
      {/* eslint-disable-next-line @next/next/no-img-element */}
      <img src="/mark-paper.svg"   className="logo-mark-paper"   alt="" aria-hidden="true" width={28} height={28} style={{ width: 28, height: 28, flexShrink: 0 }} />
      {/* eslint-disable-next-line @next/next/no-img-element */}
      <img src="/lockup-light.svg" className="logo-lockup-light" alt="" aria-hidden="true" height={28} style={{ height: 28, width: "auto", flexShrink: 0 }} />
      {/* eslint-disable-next-line @next/next/no-img-element */}
      <img src="/lockup-dark.svg"  className="logo-lockup-dark"  alt="" aria-hidden="true" height={28} style={{ height: 28, width: "auto", flexShrink: 0 }} />
    </>
  )
}

function ThemeToggle() {
  const { theme } = useSettings()
  const isDark = theme === "night"
  const toggle = () => {
    const nextTheme = isDark ? "notebook" : "night"
    updateSettings({ theme: nextTheme } as { theme: Theme })
    track(EVENTS.THEME_TOGGLED, { to_theme: nextTheme })
  }
  return (
    <button
      onClick={toggle}
      aria-label={isDark ? "Switch to light theme" : "Switch to dark theme"}
      style={{
        display: "inline-flex",
        alignItems: "center",
        gap: "0.3rem",
        height: 44,
        minWidth: 44,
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
        touchAction: "manipulation",
      }}
    >
      <span aria-hidden="true">{isDark ? "◑" : "◐"}</span>
      <span className="theme-label">{isDark ? "Dark" : "Light"}</span>
    </button>
  )
}

function HamburgerIcon({ open }: { open: boolean }) {
  return (
    <svg width="20" height="20" viewBox="0 0 20 20" fill="none" aria-hidden="true">
      {open ? (
        <>
          <line x1="4" y1="4" x2="16" y2="16" stroke="currentColor" strokeWidth="2" strokeLinecap="round" />
          <line x1="16" y1="4" x2="4" y2="16" stroke="currentColor" strokeWidth="2" strokeLinecap="round" />
        </>
      ) : (
        <>
          <line x1="3" y1="6" x2="17" y2="6" stroke="currentColor" strokeWidth="2" strokeLinecap="round" />
          <line x1="3" y1="10" x2="17" y2="10" stroke="currentColor" strokeWidth="2" strokeLinecap="round" />
          <line x1="3" y1="14" x2="17" y2="14" stroke="currentColor" strokeWidth="2" strokeLinecap="round" />
        </>
      )}
    </svg>
  )
}

function SiteHeader() {
  const pathname = usePathname() || "/"
  const norm = (p: string) => (p.endsWith("/") ? p : `${p}/`)
  const current = norm(pathname)
  const [menuOpen, setMenuOpen] = React.useState(false)

  // Close mobile menu on route change
  // eslint-disable-next-line react-hooks/set-state-in-effect
  React.useEffect(() => { setMenuOpen(false) }, [pathname])

  // Close on Escape
  React.useEffect(() => {
    if (!menuOpen) return
    const onKey = (e: KeyboardEvent) => { if (e.key === "Escape") setMenuOpen(false) }
    window.addEventListener("keydown", onKey)
    return () => window.removeEventListener("keydown", onKey)
  }, [menuOpen])

  // Lock body scroll when menu is open
  React.useEffect(() => {
    document.body.style.overflow = menuOpen ? "hidden" : ""
    return () => { document.body.style.overflow = "" }
  }, [menuOpen])

  return (
    <>
      <style>{`
        /* Mobile nav breakpoint ------------------------------------------------ */
        @media (max-width: 1023px) {
          .site-nav-desktop { display: none !important; }
          .mobile-menu-btn  { display: inline-flex !important; }
          .theme-label      { display: none !important; }
        }
        /* Logo: theme + breakpoint switching ----------------------------------- */
        .logo-mark-ink    { display: block; }
        .logo-mark-paper  { display: none; }
        .logo-lockup-light { display: none; }
        .logo-lockup-dark  { display: none; }
        [data-theme="night"] .logo-mark-ink   { display: none; }
        [data-theme="night"] .logo-mark-paper { display: block; }
        @media (min-width: 1024px) {
          .logo-mark-ink, .logo-mark-paper { display: none !important; }
          .logo-lockup-light { display: block; }
          [data-theme="night"] .logo-lockup-light { display: none; }
          [data-theme="night"] .logo-lockup-dark  { display: block; }
        }
        @media (min-width: 1024px) {
          .mobile-menu-btn  { display: none !important; }
          .mobile-nav-panel { display: none !important; }
        }
        /* Mobile nav panel */
        .mobile-nav-panel {
          position: fixed;
          top: 56px;
          left: 0;
          right: 0;
          bottom: 0;
          z-index: 38;
          background: var(--ll-desk);
          overflow-y: auto;
          -webkit-overflow-scrolling: touch;
          display: flex;
          flex-direction: column;
        }
        .mobile-nav-link {
          display: flex;
          align-items: center;
          padding: 16px 20px;
          font-family: var(--font-serif);
          font-size: 20px;
          font-weight: 600;
          color: var(--ll-ink);
          text-decoration: none;
          border-bottom: 1px solid var(--ll-pencil-mark);
          -webkit-tap-highlight-color: transparent;
          touch-action: manipulation;
          min-height: 56px;
        }
        .mobile-nav-link.active-mobile {
          color: var(--ll-marker);
          box-shadow: inset 4px 0 0 var(--ll-marker);
        }
        /* Suppress tap flash on mobile */
        button, a { -webkit-tap-highlight-color: transparent; }
      `}</style>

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
          overflowX: "hidden",
        }}
      >
        <div
          style={{
            display: "flex",
            alignItems: "center",
            gap: 8,
            width: "100%",
            maxWidth: 1320,
            margin: "0 auto",
            padding: "0 16px",
          }}
        >
          {/* Logo */}
          <Link
            href="/"
            style={{ display: "flex", alignItems: "center", gap: 8, textDecoration: "none", flexShrink: 0 }}
            className="rounded-sm outline-offset-2 focus-visible:outline-2 focus-visible:outline-focus"
            aria-label={SITE.name}
          >
            <OpsLogo />
          </Link>

          {/* Desktop nav */}
          <nav aria-label="Site" className="site-nav-desktop" style={{ display: "flex", alignItems: "stretch", height: 56, flex: 1 }}>
            {NAV.map((n) => {
              const active = current === norm(n.href) || current.startsWith(norm(n.href))
              return (
                <Link
                  key={n.href}
                  href={n.href}
                  style={{
                    display: "flex",
                    alignItems: "center",
                    padding: "0 11px",
                    fontFamily: "var(--font-text)",
                    fontSize: 14,
                    fontWeight: 500,
                    color: active ? "var(--ll-ink)" : "var(--ll-ink-soft)",
                    textDecoration: "none",
                    boxShadow: active ? "inset 0 -2px 0 var(--ll-marker)" : "none",
                    transition: "color 0.1s",
                    whiteSpace: "nowrap",
                  }}
                  onMouseEnter={e => { if (!active) (e.currentTarget as HTMLElement).style.color = "var(--ll-ink)" }}
                  onMouseLeave={e => { if (!active) (e.currentTarget as HTMLElement).style.color = "var(--ll-ink-soft)" }}
                >
                  {n.label}
                </Link>
              )
            })}
          </nav>

          {/* Center: Drag Dial — takes flex space on mobile */}
          <div style={{ flex: 1, display: "flex", justifyContent: "center" }}>
            <CompactDragDial />
          </div>

          {/* Right: Actions */}
          <div style={{ display: "flex", alignItems: "center", gap: 6, flexShrink: 0 }}>
            <SearchButton />
            <SettingsMenu />
            <ThemeToggle />
            {/* Hamburger — mobile only (shown via CSS) */}
            <button
              className="mobile-menu-btn"
              onClick={() => setMenuOpen((o) => !o)}
              aria-expanded={menuOpen}
              aria-controls="mobile-nav"
              aria-label={menuOpen ? "Close navigation" : "Open navigation"}
              style={{
                display: "none", // overridden by CSS on mobile
                alignItems: "center",
                justifyContent: "center",
                width: 44,
                height: 44,
                background: "transparent",
                border: "1px solid var(--ll-pencil-mark)",
                borderRadius: 6,
                cursor: "pointer",
                color: "var(--ll-ink)",
                flexShrink: 0,
                touchAction: "manipulation",
              }}
            >
              <HamburgerIcon open={menuOpen} />
            </button>
          </div>
        </div>
      </header>

      {/* Mobile nav panel */}
      {menuOpen && (
        <nav id="mobile-nav" aria-label="Site mobile" className="mobile-nav-panel">
          {NAV.map((n) => {
            const active = current === norm(n.href) || current.startsWith(norm(n.href))
            return (
              <Link
                key={n.href}
                href={n.href}
                className={`mobile-nav-link${active ? " active-mobile" : ""}`}
                onClick={() => setMenuOpen(false)}
              >
                {n.label}
              </Link>
            )
          })}
          {/* Settings and theme in drawer */}
          <div style={{ padding: "16px 20px", borderBottom: "1px solid var(--ll-pencil-mark)", display: "flex", gap: 8, alignItems: "center" }}>
            <ThemeToggle />
            <SettingsMenu />
          </div>
        </nav>
      )}
    </>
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
