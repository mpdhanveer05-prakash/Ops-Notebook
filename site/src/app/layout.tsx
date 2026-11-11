import type { Metadata } from "next"
import { IBM_Plex_Mono, IBM_Plex_Sans } from "next/font/google"

import "./globals.css"
import "@/styles/site.css"

import { AppShell, type ShellZone } from "@/components/site/app-shell"
import { moduleById, zones } from "@/lib/data"
import { themeInitScript } from "@/lib/settings"
import { SITE } from "@/lib/site"
import { cn } from "@/lib/utils"

import { Providers } from "./providers"

const plexMono = IBM_Plex_Mono({ subsets: ["latin"], weight: ["400", "500"], variable: "--font-mono" })
const plexSans = IBM_Plex_Sans({ subsets: ["latin"], weight: ["400", "600"], variable: "--font-text" })

const BASE = process.env.NEXT_PUBLIC_BASE_PATH || ""

export const metadata: Metadata = {
  title: { default: SITE.name, template: `%s · ${SITE.name}` },
  description: SITE.tagline,
}

const shellZones: ShellZone[] = zones.map((z) => ({
  id: z.id,
  title: z.title,
  modules: z.modules.map((id) => {
    const m = moduleById.get(id)!
    return { id: m.id, slug: m.slug, title: m.title, resources: m.resources }
  }),
}))

export default function RootLayout({ children }: LayoutProps<"/">) {
  return (
    <html lang="en" data-theme="notebook" suppressHydrationWarning className={cn("antialiased", plexMono.variable, plexSans.variable)}>
      <head>
        <script dangerouslySetInnerHTML={{ __html: themeInitScript }} />
        {/* Self-hosted Kevin Sans. data-ll-fonts stops the ink engine fetching it from the Looseleaf site. */}
        <link rel="stylesheet" href={`${BASE}/fonts/kevin-sans/kevin-sans.css`} data-ll-fonts="" />
      </head>
      <body className="min-h-svh bg-background text-foreground">
        <Providers>
          <AppShell zones={shellZones}>{children}</AppShell>
        </Providers>
      </body>
    </html>
  )
}
