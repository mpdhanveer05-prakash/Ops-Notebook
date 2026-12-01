import type { Metadata, Viewport } from "next"
import { Bricolage_Grotesque, DM_Mono, IBM_Plex_Mono, IBM_Plex_Sans, Source_Serif_4 } from "next/font/google"

import "./globals.css"
import "@/styles/site.css"

import { AppShell, type ShellZone } from "@/components/site/app-shell"
import { PARTS, courses, lessonsOf } from "@/lib/curriculum"
import { moduleById, zones } from "@/lib/data"
import { themeInitScript } from "@/lib/settings"
import { SITE } from "@/lib/site"
import { cn } from "@/lib/utils"

import { Providers } from "./providers"
import { DragDialTimerProvider } from "@/contexts/drag-dial-context"
import { PostHogPageview } from "@/components/site/posthog-pageview"

const plexMono = IBM_Plex_Mono({ subsets: ["latin"], weight: ["400", "500"], variable: "--font-mono" })
const plexSans = IBM_Plex_Sans({ subsets: ["latin"], weight: ["400", "500", "600"], variable: "--font-text" })
const sourceSerif4 = Source_Serif_4({ subsets: ["latin"], weight: ["400", "600", "700"], variable: "--font-serif-var" })
const bricolage = Bricolage_Grotesque({ subsets: ["latin"], weight: ["400", "500", "600"], variable: "--font-bricolage" })
const dmMono = DM_Mono({ subsets: ["latin"], weight: ["400", "500"], variable: "--font-dm-mono" })

const BASE = process.env.NEXT_PUBLIC_BASE_PATH || ""

export const metadata: Metadata = {
  title: { default: SITE.name, template: `%s · ${SITE.name}` },
  description: SITE.tagline,
  icons: {
    icon: [
      { url: "/favicon.ico", sizes: "32x32" },
      { url: "/favicon.svg", type: "image/svg+xml" },
    ],
    apple: { url: "/apple-touch-icon.png" },
  },
  openGraph: {
    title: SITE.name,
    description: SITE.tagline,
    images: [{ url: "/og-image.png", width: 1024, height: 1024, alt: SITE.name }],
  },
  twitter: {
    card: "summary_large_image",
    images: ["/og-image.png"],
  },
}

export const viewport: Viewport = {
  width: "device-width",
  initialScale: 1,
  viewportFit: "cover", // respect notch/safe areas on iPhone
  themeColor: [
    { media: "(prefers-color-scheme: light)", color: "#f0ece3" },
    { media: "(prefers-color-scheme: dark)", color: "#111418" },
  ],
}

const shellZones: ShellZone[] = [
  ...Object.entries(PARTS).map(([part, title]) => ({
    id: `part-${part}`,
    title: `${part}. ${title}`,
    modules: courses
      .filter((c) => c.part === part)
      .map((c) => ({ id: c.id, title: c.syllabus.title, href: `/courses/${c.slug}/`, ids: lessonsOf(c).map((l) => l.id), kind: "lessons" as const })),
  })),
  {
    id: "library",
    title: "Resource library (research)",
    modules: zones.flatMap((z) =>
      z.modules.map((id) => {
        const m = moduleById.get(id)!
        return { id: `R${m.id}`, title: m.title, href: `/modules/${m.slug}/`, ids: m.resources, kind: "resources" as const }
      })
    ),
  },
]

export default function RootLayout({ children }: LayoutProps<"/">) {
  return (
    <html lang="en" data-theme="light" suppressHydrationWarning className={cn("antialiased", plexMono.variable, plexSans.variable, sourceSerif4.variable, bricolage.variable, dmMono.variable)}>
      <head>
        <script dangerouslySetInnerHTML={{ __html: themeInitScript }} />
      </head>
      <body className="min-h-svh bg-background text-foreground">
        <Providers>
          <PostHogPageview />
          <DragDialTimerProvider>
            <AppShell zones={shellZones}>{children}</AppShell>
          </DragDialTimerProvider>
        </Providers>
      </body>
    </html>
  )
}
