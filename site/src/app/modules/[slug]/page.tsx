import type { Metadata } from "next"
import Link from "next/link"
import { notFound } from "next/navigation"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Breadcrumb, BreadcrumbItem, BreadcrumbLink, BreadcrumbList, BreadcrumbPage, BreadcrumbSeparator } from "@/components/ui/breadcrumb"
import { Button } from "@/components/ui/button"
import { IndexCard, IndexCardContent, IndexCardHeader, IndexCardTitle } from "@/components/ui/index-card"
import { ItemGroup } from "@/components/ui/item"
import { Lettering } from "@/components/ui/lettering"
import { H2 } from "@/components/ui/typography"
import { Density } from "@/components/site/density"
import { CheckpointList, ResourceProgress } from "@/components/site/progress-controls"
import { ResourceItem } from "@/components/site/resource-item"
import { deprecationById, getModuleBySlug, modules, projectById, resourceByKey } from "@/lib/data"

export function generateStaticParams() {
  return modules.map((m) => ({ slug: m.slug }))
}

export async function generateMetadata({ params }: PageProps<"/modules/[slug]">): Promise<Metadata> {
  const { slug } = await params
  const m = getModuleBySlug(slug)
  return m ? { title: `${m.id} ${m.title}`, description: m.overview.slice(0, 160) } : {}
}

export default async function ModulePage({ params }: PageProps<"/modules/[slug]">) {
  const { slug } = await params
  const m = getModuleBySlug(slug)
  if (!m) notFound()

  const idx = modules.findIndex((x) => x.id === m.id)
  const prev = modules[idx - 1]
  const next = modules[idx + 1]
  const core = m.resources.map((k) => resourceByKey.get(k)!)
  const also = m.alsoRelevant.map((k) => resourceByKey.get(k)!)
  const deps = m.deprecations.map((id) => deprecationById.get(id)).filter((d) => d !== undefined)

  return (
    <Density value="compact">
      <article className="grid gap-10 [&>*]:min-w-0">
        <header className="grid gap-4 [&>*]:min-w-0">
          <Breadcrumb>
            <BreadcrumbList>
              <BreadcrumbItem>
                <BreadcrumbLink asChild>
                  <Link href="/modules/">Modules</Link>
                </BreadcrumbLink>
              </BreadcrumbItem>
              <BreadcrumbSeparator />
              <BreadcrumbItem>
                <BreadcrumbPage>
                  {m.id} {m.title}
                </BreadcrumbPage>
              </BreadcrumbItem>
            </BreadcrumbList>
          </Breadcrumb>
          <p className="font-mono text-sm text-pencil-text">MODULE {m.id}</p>
          <Lettering as="h1" size="md" className="break-words hyphens-auto">
            {m.title}
          </Lettering>
          <p className="prose-text max-w-3xl text-ink-soft">{m.overview}</p>
          <div className="max-w-sm">
            <ResourceProgress keys={m.resources} label="Core resources done" />
          </div>
        </header>

        <IndexCard className="max-w-none">
          <IndexCardHeader>
            <IndexCardTitle>Act on this module</IndexCardTitle>
          </IndexCardHeader>
          <IndexCardContent>
            <CheckpointList moduleId={m.id} />
          </IndexCardContent>
        </IndexCard>

        <section aria-labelledby="concepts" className="grid gap-3 [&>*]:min-w-0">
          <H2 id="concepts">Important concepts</H2>
          <ul className="prose-text grid list-disc gap-1 ps-6 sm:grid-cols-2">
            {m.concepts.map((c) => (
              <li key={c}>{c}</li>
            ))}
          </ul>
        </section>

        {deps.length > 0 && (
          <section aria-labelledby="outdated" className="grid gap-3 [&>*]:min-w-0">
            <H2 id="outdated">Before you follow an older tutorial</H2>
            <div className="grid gap-3 [&>*]:min-w-0">
              {deps.slice(0, 6).map((d) => (
                <Alert key={d.id} variant="warning">
                  <AlertTitle>
                    {d.technology} · {d.status}
                    {d.effective ? ` (${d.effective})` : ""}
                  </AlertTitle>
                  <AlertDescription className="prose-text text-sm">{d.replacement_or_action || d.change}</AlertDescription>
                </Alert>
              ))}
            </div>
          </section>
        )}

        <section aria-labelledby="resources" className="grid gap-3 [&>*]:min-w-0">
          <H2 id="resources">Recommended learning order</H2>
          <p className="prose-text text-sm text-ink-soft">Sorted by learning stage, then difficulty, theory before practice. Tick each one as you finish it.</p>
          <ItemGroup className="grid gap-3 [&>*]:min-w-0">
            {core.map((r, i) => (
              <ResourceItem key={r.key} r={r} index={i + 1} />
            ))}
          </ItemGroup>
        </section>

        {also.length > 0 && (
          <section aria-labelledby="also" className="grid gap-3 [&>*]:min-w-0">
            <H2 id="also">Also relevant</H2>
            <p className="prose-text text-sm text-ink-soft">These live in another module but are worth knowing here.</p>
            <ItemGroup className="grid gap-3 [&>*]:min-w-0">
              {also.map((r) => (
                <ResourceItem key={r.key} r={r} />
              ))}
            </ItemGroup>
          </section>
        )}

        <section aria-labelledby="exercises" className="grid gap-3 [&>*]:min-w-0">
          <H2 id="exercises">Practical exercises</H2>
          <ol className="prose-text grid list-decimal gap-1.5 ps-6">
            {m.exercises.map((e) => (
              <li key={e}>{e}</li>
            ))}
          </ol>
        </section>

        {m.projects.length > 0 && (
          <section aria-labelledby="projects" className="grid gap-3 [&>*]:min-w-0">
            <H2 id="projects">Related projects</H2>
            <ul className="prose-text grid gap-1.5">
              {m.projects.map((id) => {
                const p = projectById.get(id)
                return (
                  <li key={id}>
                    <strong>{id}</strong> {p ? `${p.title} (${p.level})` : ""}
                  </li>
                )
              })}
            </ul>
          </section>
        )}

        <section aria-labelledby="career" className="grid gap-3 [&>*]:min-w-0">
          <H2 id="career">Career relevance</H2>
          <p className="prose-text">{m.career}</p>
          <p className="prose-text text-ink-soft">{m.coreVsOptional}</p>
        </section>

        <nav aria-label="Module navigation" className="flex flex-wrap justify-between gap-3">
          {prev ? (
            <Button variant="outline" asChild>
              <Link href={`/modules/${prev.slug}/`}>← {prev.id} {prev.title}</Link>
            </Button>
          ) : (
            <span />
          )}
          {next && (
            <Button asChild>
              <Link href={`/modules/${next.slug}/`}>
                {next.id} {next.title} →
              </Link>
            </Button>
          )}
        </nav>
      </article>
    </Density>
  )
}
