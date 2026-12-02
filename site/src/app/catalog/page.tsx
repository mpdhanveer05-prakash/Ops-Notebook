import type { Metadata } from "next"
import { Suspense } from "react"

import { Lettering } from "@/components/ui/lettering"
import { Skeleton } from "@/components/ui/skeleton"
import { CatalogTable } from "@/components/site/catalog-table"
import { Density } from "@/components/site/density"
import { catalogRows, modules, modulesData, stats } from "@/lib/data"

export const metadata: Metadata = {
  title: "Resource catalog",
  description: "Every verified free resource in one filterable table.",
}

export default function CatalogPage() {
  const rows = catalogRows()
  const moduleSlugs = Object.fromEntries(modules.map((m) => [m.id, m.slug]))
  return (
    <Density value="calm">
      <div className="page-content" style={{ paddingTop: "clamp(40px,6cqi,72px)", paddingBottom: "clamp(40px,6cqi,72px)" }}>
      <div className="grid gap-6 [&>*]:min-w-0">
        <header className="grid gap-3 [&>*]:min-w-0">
          <Lettering as="h1" size="md" className="break-words hyphens-auto">
            Resource catalog
          </Lettering>
          <p className="prose-text max-w-3xl text-ink-soft">
            All {rows.length} core resources, each link checked on {stats.lastVerified}. Filter by module, level, theory or practice, and cost.
            Filters stay in the address bar, so you can share a filtered view.
          </p>
        </header>
        {/* useSearchParams needs a Suspense boundary in a static export. */}
        <Suspense fallback={<Skeleton className="h-96 w-full" />}>
          <CatalogTable rows={rows} moduleNames={modulesData.names} moduleSlugs={moduleSlugs} />
        </Suspense>
      </div>
      </div>
    </Density>
  )
}
