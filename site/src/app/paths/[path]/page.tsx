import type { Metadata } from "next"
import Link from "next/link"
import { notFound } from "next/navigation"

import { Badge } from "@/components/ui/badge"
import { H2 } from "@/components/ui/typography"
import { LessonsProgress } from "@/components/site/curriculum-controls"
import { AnalyticsEvent } from "@/components/site/analytics-event"
import { Density } from "@/components/site/density"
import { type Course, careerPaths, courseById, courses, lessonsOf } from "@/lib/curriculum"

export function generateStaticParams() {
  return Object.keys(careerPaths).map((path) => ({ path }))
}

export async function generateMetadata({ params }: PageProps<"/paths/[path]">): Promise<Metadata> {
  const name = careerPaths[(await params).path]
  return name ? { title: `${name} path` } : {}
}

/** Prerequisites first: a stable topological order of the given courses. */
function studyOrder(list: Course[]): Course[] {
  const ids = new Set(list.map((c) => c.id))
  const out: Course[] = []
  const seen = new Set<string>()
  const visit = (c: Course) => {
    if (seen.has(c.id)) return
    seen.add(c.id)
    for (const r of c.requires) if (ids.has(r)) visit(courseById.get(r)!)
    out.push(c)
  }
  list.forEach(visit)
  return out
}

function CourseRow({ c }: { c: Course }) {
  const ids = lessonsOf(c).map((l) => l.id)
  return (
    <li className="grid gap-2 border-b border-dashed border-pencil-mark pb-3 sm:grid-cols-[1fr_14rem] sm:items-center">
      <div>
        <Link href={`/courses/${c.slug}/`} className="font-hand text-lg text-link hover:underline">
          <span className="font-mono text-xs text-pencil-text">{c.id}</span> {c.syllabus.title}
        </Link>
        <p className="font-mono text-xs text-pencil-text">
          {ids.length} lessons · ~{c.syllabus.estimated_hours} h · {c.syllabus.entry_level} → {c.syllabus.exit_level}
        </p>
      </div>
      <LessonsProgress ids={ids} label="Done" />
    </li>
  )
}

export default async function PathPage({ params }: PageProps<"/paths/[path]">) {
  const key = (await params).path
  const name = careerPaths[key]
  if (!name) notFound()
  const core = studyOrder(courses.filter((c) => c.paths[key] === "core"))
  const choice = courses.filter((c) => c.paths[key] === "choice")
  const rec = studyOrder(courses.filter((c) => c.paths[key] === "recommended"))
  const hours = (l: Course[]) => l.reduce((s, c) => s + c.syllabus.estimated_hours, 0)

  return (
    <Density value="compact">
      <div className="page-content" style={{ paddingTop: "clamp(40px,6cqi,72px)", paddingBottom: "clamp(40px,6cqi,72px)" }}>
      <AnalyticsEvent event="path_viewed" props={{ path_slug: key }} />
      <article className="grid gap-8 [&>*]:min-w-0">
        <header className="grid gap-3 [&>*]:min-w-0">
          <p className="font-mono text-sm text-pencil-text">
            <Link href="/paths/" className="hover:underline">
              ← All career paths
            </Link>
          </p>
          <h1 className="font-serif text-5xl font-bold leading-tight tracking-tight text-balance text-ink break-words hyphens-auto">
            {name}
          </h1>
          <div className="flex flex-wrap gap-1.5">
            <Badge variant="outline">{core.length} core courses</Badge>
            {choice.length > 0 && <Badge variant="outline">+ one first cloud</Badge>}
            <Badge variant="outline">core ~{hours(core) + (choice.length ? (courseById.get("C17")?.syllabus.estimated_hours ?? 0) : 0)} h</Badge>
            <Badge variant="outline">recommended +{hours(rec)} h</Badge>
          </div>
        </header>

        <section aria-labelledby="core" className="grid gap-3">
          <H2 id="core">Core courses, in study order</H2>
          <ol className="grid gap-3">
            {core.map((c) => (
              <CourseRow key={c.id} c={c} />
            ))}
          </ol>
        </section>

        {choice.length > 0 && (
          <section aria-labelledby="cloud" className="grid gap-3">
            <H2 id="cloud">Choose one cloud</H2>
            <p className="prose-text text-sm text-ink-soft">
              AWS is the default (it appears in the most job postings). Choose Azure for Microsoft-centric employers and many IT-services
              roles; Google Cloud is usually a second cloud.
            </p>
            <ul className="grid gap-3">
              {choice.map((c) => (
                <CourseRow key={c.id} c={c} />
              ))}
            </ul>
          </section>
        )}

        {rec.length > 0 && (
          <section aria-labelledby="rec" className="grid gap-3">
            <H2 id="rec">Recommended next</H2>
            <ul className="grid gap-3">
              {rec.map((c) => (
                <CourseRow key={c.id} c={c} />
              ))}
            </ul>
          </section>
        )}
      </article>
      </div>
    </Density>
  )
}
