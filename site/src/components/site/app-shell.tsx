"use client"

import Link from "next/link"
import { usePathname } from "next/navigation"
import * as React from "react"

import { BrandTile } from "@/components/blocks/sidebar-shared/sidebar-brand"
import { PageSheet } from "@/components/blocks/sidebar-shared/sidebar-page"
import { Collapsible, CollapsibleContent, CollapsibleTrigger } from "@/components/ui/collapsible"
import { Icon } from "@/components/ui/icon"
import { Separator } from "@/components/ui/separator"
import {
  Sidebar,
  SidebarContent,
  SidebarFooter,
  SidebarGroup,
  SidebarGroupContent,
  SidebarGroupLabel,
  SidebarHeader,
  SidebarMenu,
  SidebarMenuBadge,
  SidebarMenuButton,
  SidebarMenuItem,
  SidebarProvider,
  SidebarTrigger,
} from "@/components/ui/sidebar"
import { SearchButton } from "@/components/site/search"
import { SettingsMenu } from "@/components/site/settings-menu"
import { countDone, countLessonsDone, useProgress } from "@/lib/progress"
import { NAV, SITE } from "@/lib/site"

export interface ShellModule {
  id: string
  title: string
  href: string
  /** lesson IDs (kind "lessons") or research resource keys (kind "resources") used for the progress badge */
  ids: string[]
  kind: "lessons" | "resources"
}
export interface ShellZone {
  id: string
  title: string
  modules: ShellModule[]
}

const norm = (p: string) => (p.endsWith("/") ? p : `${p}/`)

function ModuleProgress({ ids, kind }: { ids: string[]; kind: ShellModule["kind"] }) {
  const progress = useProgress()
  const done = kind === "lessons" ? countLessonsDone(progress, ids) : countDone(progress, ids)
  return (
    <SidebarMenuBadge aria-label={`${done} of ${ids.length} ${kind} done`}>
      {done}/{ids.length}
    </SidebarMenuBadge>
  )
}

function AppSidebar({ zones }: { zones: ShellZone[] }) {
  const pathname = norm(usePathname() || "/")
  return (
    <Sidebar aria-label="Site" className="top-(--header-height) h-[calc(100svh-var(--header-height))]!">
      <SidebarHeader>
        <SidebarMenu>
          {NAV.map((n) => (
            <SidebarMenuItem key={n.href}>
              <SidebarMenuButton asChild isActive={pathname === n.href}>
                <Link href={n.href}>
                  <Icon name={n.icon} />
                  <span>{n.label}</span>
                </Link>
              </SidebarMenuButton>
            </SidebarMenuItem>
          ))}
        </SidebarMenu>
      </SidebarHeader>
      <SidebarContent>
        {zones.map((z) => {
          const open = z.modules.some((m) => pathname.startsWith(m.href))
          return (
            <SidebarGroup key={z.id}>
              <Collapsible defaultOpen={open || z.id === "part-A" || z.id === "part-B"} className="group/zone">
                <SidebarGroupLabel asChild>
                  <CollapsibleTrigger className="w-full justify-between">
                    {z.title}
                    <Icon name="chevron-right" className="transition-transform group-data-[state=open]/zone:rotate-90" />
                  </CollapsibleTrigger>
                </SidebarGroupLabel>
                <CollapsibleContent>
                  <SidebarGroupContent>
                    <SidebarMenu>
                      {z.modules.map((m) => {
                        const href = m.href
                        return (
                          <SidebarMenuItem key={m.id}>
                            <SidebarMenuButton asChild isActive={pathname === href} tooltip={m.title} className="pe-12">
                              <Link href={href}>
                                <span className="font-mono text-xs text-pencil-text">{m.id}</span>
                                <span className="truncate">{m.title}</span>
                              </Link>
                            </SidebarMenuButton>
                            <ModuleProgress ids={m.ids} kind={m.kind} />
                          </SidebarMenuItem>
                        )
                      })}
                    </SidebarMenu>
                  </SidebarGroupContent>
                </CollapsibleContent>
              </Collapsible>
            </SidebarGroup>
          )
        })}
      </SidebarContent>
      <SidebarFooter>
        <p className="px-2 text-sm text-pencil-text">Progress is saved in this browser only.</p>
      </SidebarFooter>
    </Sidebar>
  )
}

function SiteHeader() {
  return (
    <header
      data-slot="site-header"
      className="ll-paper ll-stock-paper ll-tooth-cold sticky top-0 z-50 flex w-full items-center [--ll-sheet-shadow:var(--ll-shadow-hair)]"
    >
      <div className="relative flex h-(--header-height) w-full items-center gap-2 px-3 sm:px-4">
        <SidebarTrigger className="size-8" />
        <Separator orientation="vertical" className="me-1 data-[orientation=vertical]:h-4" />
        <Link href="/" className="flex items-center gap-2 rounded-sm outline-offset-2 focus-visible:outline-2 focus-visible:outline-focus">
          <BrandTile icon="terminal" small />
          <span className="font-hand text-lg font-bold">{SITE.name}</span>
        </Link>
        <div className="ms-auto flex items-center gap-1.5">
          <SearchButton />
          <SettingsMenu />
        </div>
        <Separator className="absolute inset-x-0 bottom-0 w-auto" />
      </div>
    </header>
  )
}

export function AppShell({ zones, children }: { zones: ShellZone[]; children: React.ReactNode }) {
  return (
    <div className="[--header-height:calc(--spacing(14))]">
      <a href="#main" className="skip-link font-hand">
        Skip to content
      </a>
      <SidebarProvider className="flex-col overflow-x-clip">
        <SiteHeader />
        <div className="flex min-h-0 flex-1">
          <AppSidebar zones={zones} />
          <PageSheet>
            <div id="main" tabIndex={-1} className="mx-auto w-full min-w-0 max-w-5xl px-4 py-8 outline-none sm:px-8" data-pagefind-body>
              {children}
            </div>
          </PageSheet>
        </div>
      </SidebarProvider>
    </div>
  )
}
