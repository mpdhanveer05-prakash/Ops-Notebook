import Link from "next/link"

import { Button } from "@/components/ui/button"
import { Highlight } from "@/components/ui/highlight"
import { IndexCard, IndexCardContent, IndexCardHeader, IndexCardTitle } from "@/components/ui/index-card"
import { Lettering } from "@/components/ui/lettering"
import { H2 } from "@/components/ui/typography"
import { Density } from "@/components/site/density"
import { ResourceProgress } from "@/components/site/progress-controls"
import { coreResources, moduleById, stats, zones } from "@/lib/data"
import { SITE } from "@/lib/site"

export default function HomePage() {
  const counts = [
    { n: stats.core_verified, label: "verified resources" },
    { n: stats.free_fully, label: "completely free" },
    { n: stats.paths, label: "career paths" },
    { n: stats.postings, label: "job postings analysed" },
  ]
  return (
    <Density value="comfortable">
      <div className="grid gap-14 [&>*]:min-w-0">
        <section className="grid gap-5 pt-4 [&>*]:min-w-0">
          <p className="font-mono text-sm text-pencil-text">DEVOPS · SRE · CLOUD · PLATFORM</p>
          <Lettering as="h1" size="lg" className="break-words">
            {SITE.name}
          </Lettering>
          <p className="prose-text max-w-2xl text-lg">
            Learn DevOps from zero to job-ready with resources that are <Highlight>free, verified and in the right order</Highlight>. Every link was
            opened and checked, and the order follows what {stats.postings} real job postings ask for.
          </p>
          <div className="flex flex-wrap gap-3">
            <Button asChild size="lg">
              <Link href="/modules/01-foundations/">Start at module 01</Link>
            </Button>
            <Button asChild size="lg" variant="outline">
              <Link href="/catalog/">Browse the catalog</Link>
            </Button>
          </div>
        </section>

        <section aria-label="By the numbers" className="grid grid-cols-2 gap-4 md:grid-cols-4">
          {counts.map((c, i) => (
            <IndexCard key={c.label} seed={`count-${i}`}>
              <IndexCardContent className="grid gap-1 py-2">
                <span className="font-mono text-3xl">{c.n}</span>
                <span className="font-hand">{c.label}</span>
              </IndexCardContent>
            </IndexCard>
          ))}
        </section>

        <section aria-labelledby="curriculum" className="grid gap-5 [&>*]:min-w-0">
          <H2 id="curriculum">The curriculum</H2>
          <p className="prose-text max-w-3xl text-ink-soft">
            Twenty modules in four zones. Your progress is saved in this browser only; nothing is sent anywhere.
          </p>
          <div className="grid gap-5 md:grid-cols-2">
            {zones.map((z) => (
              <IndexCard key={z.id} seed={z.id}>
                <IndexCardHeader>
                  <IndexCardTitle>{z.title}</IndexCardTitle>
                </IndexCardHeader>
                <IndexCardContent className="grid gap-3 [&>*]:min-w-0">
                  <ResourceProgress keys={z.modules.flatMap((id) => moduleById.get(id)!.resources)} label="Resources done" />
                  <ul className="grid gap-1 [&>*]:min-w-0">
                    {z.modules.map((id) => {
                      const m = moduleById.get(id)!
                      return (
                        <li key={id}>
                          <Link href={`/modules/${m.slug}/`} className="font-hand hover:underline">
                            <span className="font-mono text-xs text-pencil-text">{m.id}</span> {m.title}
                          </Link>
                        </li>
                      )
                    })}
                  </ul>
                </IndexCardContent>
              </IndexCard>
            ))}
          </div>
        </section>

        <p className="font-hand text-sm text-pencil-text">
          {coreResources.length} resources · last verified {stats.lastVerified}
        </p>
      </div>
    </Density>
  )
}
