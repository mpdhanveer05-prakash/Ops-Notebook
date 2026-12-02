import type { Metadata } from "next"
import Link from "next/link"

import { Accordion, AccordionContent, AccordionItem, AccordionTrigger } from "@/components/ui/accordion"
import { Lettering } from "@/components/ui/lettering"
import { Density } from "@/components/site/density"
import { ResourceProgress } from "@/components/site/progress-controls"
import { moduleById, resourceByKey, zones } from "@/lib/data"

export const metadata: Metadata = { title: "Modules", description: "Twenty modules in four zones, from computer fundamentals to production engineering." }

export default function ModulesPage() {
  return (
    <Density value="compact">
      <div className="page-content" style={{ paddingTop: "clamp(40px,6cqi,72px)", paddingBottom: "clamp(40px,6cqi,72px)" }}>
      <div className="grid gap-8 [&>*]:min-w-0">
        <header className="grid gap-3 [&>*]:min-w-0">
          <Lettering as="h1" size="md" className="break-words hyphens-auto">
            Modules
          </Lettering>
          <p className="prose-text max-w-3xl text-ink-soft">
            Twenty modules in four zones. Each has a guide, an ordered list of verified free resources, exercises and a related project. Open a zone
            to see its modules.
          </p>
        </header>
        {zones.map((z) => (
          <section key={z.id} aria-labelledby={`zone-${z.id}`} className="grid gap-3 [&>*]:min-w-0">
            <h2 id={`zone-${z.id}`} className="font-hand text-2xl font-bold">
              {z.title}
            </h2>
            <Accordion type="multiple">
              {z.modules.map((id) => {
                const m = moduleById.get(id)!
                return (
                  <AccordionItem key={id} value={id}>
                    <AccordionTrigger>
                      <span className="flex items-baseline gap-2">
                        <span className="font-mono text-xs text-pencil-text">{m.id}</span>
                        {m.title}
                        <span className="font-mono text-xs text-pencil-text">· {m.resources.length} resources</span>
                      </span>
                    </AccordionTrigger>
                    <AccordionContent>
                      <div className="grid gap-3 [&>*]:min-w-0">
                        <p className="prose-text text-sm">{m.overview}</p>
                        <div className="max-w-xs">
                          <ResourceProgress keys={m.resources} label="Done" />
                        </div>
                        <ol className="prose-text grid list-decimal gap-0.5 ps-6 text-sm">
                          {m.resources.slice(0, 5).map((k) => (
                            <li key={k}>{resourceByKey.get(k)!.name}</li>
                          ))}
                        </ol>
                        <Link href={`/modules/${m.slug}/`} className="font-hand text-link hover:text-link-hover hover:underline">
                          Open module {m.id} →
                        </Link>
                      </div>
                    </AccordionContent>
                  </AccordionItem>
                )
              })}
            </Accordion>
          </section>
        ))}
      </div>
      </div>
    </Density>
  )
}
