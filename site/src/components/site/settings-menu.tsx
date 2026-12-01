"use client"

import * as React from "react"

import { Button } from "@/components/ui/button"
import {
  DropdownMenu,
  DropdownMenuCheckboxItem,
  DropdownMenuContent,
  DropdownMenuLabel,
  DropdownMenuRadioGroup,
  DropdownMenuRadioItem,
  DropdownMenuSeparator,
  DropdownMenuTrigger,
} from "@/components/ui/dropdown-menu"
import { Icon } from "@/components/ui/icon"
import { type Theme, updateSettings, useSettings } from "@/lib/settings"
import { optIn, optOut } from "@/lib/analytics"

export function SettingsMenu() {
  const settings = useSettings()
  return (
    <DropdownMenu>
      <DropdownMenuTrigger asChild>
        <Button variant="ghost" size="icon-sm" aria-label="Display settings">
          <Icon name="settings" />
        </Button>
      </DropdownMenuTrigger>
      <DropdownMenuContent align="end" className="w-56">
        <DropdownMenuLabel>Theme</DropdownMenuLabel>
        <DropdownMenuRadioGroup value={settings.theme} onValueChange={(v) => updateSettings({ theme: v as Theme })}>
          <DropdownMenuRadioItem value="system">Match my system</DropdownMenuRadioItem>
          <DropdownMenuRadioItem value="notebook">Notebook (light)</DropdownMenuRadioItem>
          <DropdownMenuRadioItem value="night">Night desk (dark)</DropdownMenuRadioItem>
        </DropdownMenuRadioGroup>
        <DropdownMenuSeparator />
        <DropdownMenuCheckboxItem
          checked={settings.density === "calm"}
          onCheckedChange={(c) => updateSettings({ density: c ? "calm" : "auto" })}
        >
          Calm drawing everywhere
        </DropdownMenuCheckboxItem>
        <DropdownMenuSeparator />
        <DropdownMenuCheckboxItem
          checked={settings.analyticsEnabled}
          onCheckedChange={(c) => {
            updateSettings({ analyticsEnabled: c })
            if (c) optIn(); else optOut()
          }}
        >
          Share usage analytics
        </DropdownMenuCheckboxItem>
      </DropdownMenuContent>
    </DropdownMenu>
  )
}
