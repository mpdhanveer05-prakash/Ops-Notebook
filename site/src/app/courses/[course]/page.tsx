import type { Metadata } from "next"
import Link from "next/link"
import { notFound } from "next/navigation"

import { Accordion, AccordionContent, AccordionItem, AccordionTrigger } from "@/components/ui/accordion"
import { Badge } from "@/components/ui/badge"
import { Breadcrumb, BreadcrumbItem, BreadcrumbLink, BreadcrumbList, BreadcrumbPage, BreadcrumbSeparator } from "@/components/ui/breadcrumb"
import { Lettering } from "@/components/ui/lettering"
import { H2 } from "@/components/ui/typography"
import { LessonDoneMark, LessonsProgress } from "@/components/site/curriculum-controls"
import { AnalyticsEvent } from "@/components/site/analytics-event"
import { Density } from "@/components/site/density"
import { PARTS, careerPaths, courseById, courseBySlug, courses, isWritten, lessonHref, lessonsOf, projects } from "@/lib/curriculum"

export function generateStaticParams() {
  return courses.map((c) => ({ course: c.slug }))
}

export async function generateMetadata({ params }: PageProps<"/courses/[course]">): Promise<Metadata> {
  const c = courseBySlug.get((await params).course)
  return c ? { title: `${c.id} ${c.syllabus.title}`, description: c.syllabus.summary.slice(0, 160) } : {}
}

const ROLE: Record<string, string> = { core: "Core", choice: "Core (one cloud)", recommended: "Recommended", optional: "Optional" }

function CourseRef({ id }: { id: string }) {
  const ref = courseById.get(id.slice(0, 3))
  if (!ref) return <>{id}</>
  const href = id.length > 3 ? lessonHref(id) : `/courses/${ref.slug}/`
  return (
    <Link href={href} className="text-link hover:underline">
      {id} {id.length === 3 ? ref.syllabus.title : ""}
    </Link>
  )
}

export default async function CoursePage({ params }: PageProps<"/courses/[course]">) {
  const c = courseBySlug.get((await params).course)
  if (!c) notFound()
  const s = c.syllabus
  const ids = lessonsOf(c).map((l) => l.id)
  const sv = s.assessments.skill_validations ?? []
  const projs = (s.projects ?? []).map((id) => projects.find((p) => p.id === id)).filter((p) => p !== undefined)

  return (
    <Density value="compact">
      <div className="page-content" style={{ paddingTop: "clamp(40px,6cqi,72px)", paddingBottom: "clamp(40px,6cqi,72px)" }}>
      <AnalyticsEvent event="course_opened" props={{ course_id: c.id }} />
      <article className="grid gap-10 [&>*]:min-w-0">
        <header className="grid gap-4 [&>*]:min-w-0">
          <Breadcrumb>
            <BreadcrumbList>
              <BreadcrumbItem>
                <BreadcrumbLink asChild>
                  <Link href="/courses/">Courses</Link>
                </BreadcrumbLink>
              </BreadcrumbItem>
              <BreadcrumbSeparator />
              <BreadcrumbItem>
                <BreadcrumbPage>{c.id}</BreadcrumbPage>
              </BreadcrumbItem>
            </BreadcrumbList>
          </Breadcrumb>
          <p className="font-mono text-sm text-pencil-text">
            {c.id} · PART {c.part}: {PARTS[c.part].toUpperCase()}
          </p>
          <Lettering as="h1" size="md" className="break-words hyphens-auto">
            {s.title}
          </Lettering>
          <p className="prose-text max-w-3xl">{s.summary}</p>
          <div className="flex flex-wrap gap-1.5">
            <Badge variant="outline">
              {s.entry_level} → {s.exit_level}
            </Badge>
            <Badge variant="outline">{ids.length} lessons</Badge>
            <Badge variant="outline">~{s.estimated_hours} hours</Badge>
            <Badge variant="secondary">syllabus {s.status}</Badge>
          </div>
          <div className="max-w-sm">
            <LessonsProgress ids={ids} label="Lessons completed" />
          </div>
        </header>

        <section aria-labelledby="who" className="grid gap-4 md:grid-cols-2">
          <div className="rounded-lg border bg-card p-5 shadow-sm">
            <div className="mb-2 font-script text-[1.4rem] leading-tight font-bold" id="who">Who it is for</div>
            <div>
              <ul className="prose-text grid list-disc gap-1 ps-5 text-sm">
                {s.audience.map((a) => (
                  <li key={a}>{a}</li>
                ))}
              </ul>
            </div>
          </div>
          <div className="rounded-lg border bg-card p-5 shadow-sm">
            <div className="mb-2 font-script text-[1.4rem] leading-tight font-bold">Before you start</div>
            <div className="prose-text grid gap-2 text-sm">
              <p>
                <strong>Required:</strong>{" "}
                {(s.prerequisites.required ?? []).length
                  ? (s.prerequisites.required ?? []).map((r, i) => (
                      <span key={r}>
                        {i > 0 && ", "}
                        <CourseRef id={r} />
                      </span>
                    ))
                  : "nothing"}
              </p>
              <p>
                <strong>Environment:</strong> {s.environment.baseline}
              </p>
              <p>
                <strong>Cost:</strong> {s.environment.total_cost}
              </p>
            </div>
          </div>
        </section>

        <section aria-labelledby="outcomes" className="grid gap-3">
          <H2 id="outcomes">What you will be able to do</H2>
          <ul className="prose-text grid list-disc gap-1 ps-6">
            {s.outcomes.map((o) => (
              <li key={o.id}>{o.text}</li>
            ))}
          </ul>
        </section>

        <section aria-labelledby="modules" className="grid gap-3">
          <H2 id="modules">Modules and lessons</H2>
          <Accordion type="multiple" defaultValue={[s.modules[0].id]}>
            {s.modules.map((m) => (
              <AccordionItem key={m.id} value={m.id}>
                <AccordionTrigger>
                  <span className="flex items-baseline gap-2">
                    <span className="font-mono text-xs text-pencil-text">{m.id.split("-")[1]}</span>
                    {m.title}
                  </span>
                </AccordionTrigger>
                <AccordionContent>
                  <div className="grid gap-3">
                    {m.summary && <p className="prose-text text-sm text-ink-soft">{m.summary}</p>}
                    <ol className="grid gap-2">
                      {m.lessons.map((l) => (
                        <li key={l.id} className="flex flex-wrap items-baseline gap-x-2">
                          <span className="font-mono text-xs text-pencil-text">{l.id.split("-")[1]}</span>
                          <Link href={lessonHref(l.id)} className="font-hand text-link hover:underline">
                            {l.title}
                          </Link>
                          <LessonDoneMark lessonId={l.id} />
                          <span className="font-mono text-xs text-pencil-text">~{l.minutes} min</span>
                          {!isWritten(c, l.id) && (
                            <Badge variant="outline" size="sm">
                              in development
                            </Badge>
                          )}
                          {l.browser && (
                            <Badge variant="secondary" size="sm">
                              {l.browser.mode === "full" ? "runs in browser" : "browser practice"}
                            </Badge>
                          )}
                        </li>
                      ))}
                    </ol>
                  </div>
                </AccordionContent>
              </AccordionItem>
            ))}
          </Accordion>
        </section>

        {sv.length > 0 && (
          <section aria-labelledby="skills" className="grid gap-3">
            <H2 id="skills">How your skills are checked</H2>
            <p className="prose-text text-sm text-ink-soft">
              Quizzes check knowledge. These hands-on skill validations check that you can actually do the work.
            </p>
            <ul className="prose-text grid gap-2">
              {sv.map((v) => (
                <li key={v.id}>
                  <strong>{v.title}</strong> <span className="font-mono text-xs text-pencil-text">({v.level})</span>: {v.format}
                </li>
              ))}
            </ul>
          </section>
        )}

        {projs.length > 0 && (
          <section aria-labelledby="projects" className="grid gap-3">
            <H2 id="projects">Projects this course prepares you for</H2>
            <ul className="prose-text grid gap-1">
              {projs.map((p) => (
                <li key={p.id}>
                  <strong>{p.id}</strong> {p.title} ({p.level})
                </li>
              ))}
            </ul>
          </section>
        )}

        <section aria-labelledby="paths" className="grid gap-3">
          <H2 id="paths">Career paths</H2>
          <div className="flex flex-wrap gap-2">
            {Object.entries(c.paths)
              .filter(([, r]) => r !== "optional")
              .map(([p, r]) => (
                <Link key={p} href={`/paths/${p}/`}>
                  <Badge variant={r === "core" || r === "choice" ? "default" : "outline"}>
                    {careerPaths[p]}: {ROLE[r]}
                  </Badge>
                </Link>
              ))}
          </div>
        </section>
      </article>
      </div>
    </Density>
  )
}
