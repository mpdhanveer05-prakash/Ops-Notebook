import type { Metadata } from "next"
import Link from "next/link"
import { notFound } from "next/navigation"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Badge } from "@/components/ui/badge"
import { Breadcrumb, BreadcrumbItem, BreadcrumbLink, BreadcrumbList, BreadcrumbPage, BreadcrumbSeparator } from "@/components/ui/breadcrumb"
import { Button } from "@/components/ui/button"
import { IndexCard, IndexCardContent, IndexCardHeader, IndexCardTitle } from "@/components/ui/index-card"
import { Lettering } from "@/components/ui/lettering"
import { H2 } from "@/components/ui/typography"
import { LessonDoneButton } from "@/components/site/curriculum-controls"
import { Density } from "@/components/site/density"
import { MermaidDiagrams } from "@/components/site/mermaid-diagrams"
import {
  type Course,
  type Lesson,
  courseBySlug,
  courses,
  findLesson,
  labDir,
  lessonFile,
  lessonHref,
  lessonSlug,
  lessonsOf,
  renderMarkdownFile,
} from "@/lib/curriculum"

export function generateStaticParams() {
  return courses.flatMap((c) => lessonsOf(c).map((l) => ({ course: c.slug, lesson: lessonSlug(l.id) })))
}

function resolve(courseSlug: string, lessonParam: string) {
  const c = courseBySlug.get(courseSlug)
  if (!c) return undefined
  const id = `${c.id}-${lessonParam.toUpperCase()}`
  const found = findLesson(id)
  return found ? { c, ...found } : undefined
}

export async function generateMetadata({ params }: PageProps<"/courses/[course]/[lesson]">): Promise<Metadata> {
  const p = await params
  const r = resolve(p.course, p.lesson)
  return r ? { title: `${r.lesson.id} ${r.lesson.title}`, description: r.lesson.objectives[0] } : {}
}

const RUNTIME: Record<string, string> = {
  linux: "a Linux terminal in your browser",
  "linux-net": "two connected Linux machines in your browser",
  python: "Python in your browser",
  sql: "SQL in your browser",
  checker: "an instant checker",
  simulation: "an interactive simulation",
  drill: "practice drills",
}

function BrowserPractice({ lesson }: { lesson: Lesson }) {
  const b = lesson.browser
  if (!b) return null
  return (
    <Alert variant="info">
      <AlertTitle>
        {b.mode === "full" ? "You can do this lab in your browser" : "Practise in your browser"} · {RUNTIME[b.runtime] ?? b.runtime}
      </AlertTitle>
      <AlertDescription className="prose-text text-sm">
        {b.summary}. Nothing to install and nothing leaves your device. <em>Coming soon: browser practice is being built.</em>
      </AlertDescription>
    </Alert>
  )
}

function Planned({ c, lesson }: { c: Course; lesson: Lesson }) {
  return (
    <div className="grid gap-6">
      <Alert variant="note">
        <AlertTitle>This lesson is being written</AlertTitle>
        <AlertDescription className="prose-text text-sm">
          Here is exactly what it will teach. Lessons are published once they are written, reviewed and their commands tested.
        </AlertDescription>
      </Alert>
      <section className="grid gap-2">
        <H2>You will be able to</H2>
        <ul className="prose-text grid list-disc gap-1 ps-6">
          {lesson.objectives.map((o) => (
            <li key={o}>{o}</li>
          ))}
        </ul>
      </section>
      <section className="grid gap-2">
        <H2>Topics</H2>
        <ul className="prose-text grid list-disc gap-1 ps-6 sm:grid-cols-2">
          {lesson.topics.map((t) => (
            <li key={t}>{t}</li>
          ))}
        </ul>
      </section>
      {lesson.lab && (
        <IndexCard className="max-w-none">
          <IndexCardHeader>
            <IndexCardTitle>Lab: {lesson.lab.title}</IndexCardTitle>
          </IndexCardHeader>
          <IndexCardContent className="prose-text grid gap-2 text-sm">
            <p>{lesson.lab.summary}</p>
            <p className="font-mono text-xs text-pencil-text">
              {lesson.lab.tier} · {lesson.lab.cost}
              {lesson.troubleshooting_scenario ? " · starts from a broken environment" : ""}
            </p>
          </IndexCardContent>
        </IndexCard>
      )}
      <p className="prose-text text-sm text-ink-soft">
        Course: <Link href={`/courses/${c.slug}/`} className="text-link hover:underline">{c.syllabus.title}</Link>
      </p>
    </div>
  )
}

export default async function LessonPage({ params }: PageProps<"/courses/[course]/[lesson]">) {
  const p = await params
  const r = resolve(p.course, p.lesson)
  if (!r) notFound()
  const { c, module, lesson } = r
  const all = lessonsOf(c)
  const idx = all.findIndex((l) => l.id === lesson.id)
  const prev = all[idx - 1]
  const next = all[idx + 1]
  const file = lessonFile(c, lesson.id)
  const rendered = file ? renderMarkdownFile(file, c) : undefined
  const labFolder = lesson.lab ? labDir(c, lesson.lab.id) : undefined

  return (
    <Density value="compact">
      <article className="grid gap-8 [&>*]:min-w-0">
        <header className="grid gap-3 [&>*]:min-w-0">
          <Breadcrumb>
            <BreadcrumbList>
              <BreadcrumbItem>
                <BreadcrumbLink asChild>
                  <Link href="/courses/">Courses</Link>
                </BreadcrumbLink>
              </BreadcrumbItem>
              <BreadcrumbSeparator />
              <BreadcrumbItem>
                <BreadcrumbLink asChild>
                  <Link href={`/courses/${c.slug}/`}>{c.id}</Link>
                </BreadcrumbLink>
              </BreadcrumbItem>
              <BreadcrumbSeparator />
              <BreadcrumbItem>
                <BreadcrumbPage>{lesson.id.split("-")[1]}</BreadcrumbPage>
              </BreadcrumbItem>
            </BreadcrumbList>
          </Breadcrumb>
          <p className="font-mono text-sm text-pencil-text">
            {lesson.id} · {module.title.toUpperCase()} · LESSON {idx + 1} OF {all.length}
          </p>
          <Lettering as="h1" size="md" className="break-words hyphens-auto">
            {lesson.title}
          </Lettering>
          <div className="flex flex-wrap gap-1.5">
            <Badge variant="outline">{lesson.level}</Badge>
            <Badge variant="outline">{lesson.type}</Badge>
            <Badge variant="outline">~{lesson.minutes} min</Badge>
            {lesson.lab && <Badge variant="outline">lab: {lesson.lab.tier}</Badge>}
            <Badge variant={rendered ? "secondary" : "outline"}>{rendered ? `draft · ${rendered.meta.last_reviewed ?? ""}` : "in development"}</Badge>
          </div>
          {lesson.prerequisites && lesson.prerequisites.length > 0 && (
            <p className="prose-text text-sm text-ink-soft">
              Before this lesson:{" "}
              {lesson.prerequisites.map((id, i) => (
                <span key={id}>
                  {i > 0 && ", "}
                  <Link href={id.length > 3 ? lessonHref(id) : `/courses/`} className="text-link hover:underline">
                    {id}
                  </Link>
                </span>
              ))}
            </p>
          )}
        </header>

        <BrowserPractice lesson={lesson} />

        {rendered ? (
          <>
            <div className="lesson-prose" dangerouslySetInnerHTML={{ __html: rendered.html }} />
            {rendered.hasDiagram && <MermaidDiagrams />}
            {labFolder && lesson.lab && (
              <p className="prose-text">
                <Link href={`/courses/${c.slug}/labs/lab${lesson.lab.id.split("-LAB")[1]}/`} className="text-link hover:underline">
                  Open the full lab guide: {lesson.lab.title} →
                </Link>
              </p>
            )}
            <div className="flex flex-wrap items-center gap-3">
              <LessonDoneButton lessonId={lesson.id} />
              <span className="font-hand text-sm text-pencil-text">Progress is saved in this browser only.</span>
            </div>
          </>
        ) : (
          <Planned c={c} lesson={lesson} />
        )}

        <nav aria-label="Lesson navigation" className="flex flex-wrap justify-between gap-3">
          {prev ? (
            <Button variant="outline" asChild>
              <Link href={lessonHref(prev.id)}>← {prev.title}</Link>
            </Button>
          ) : (
            <span />
          )}
          {next && (
            <Button asChild>
              <Link href={lessonHref(next.id)}>{next.title} →</Link>
            </Button>
          )}
        </nav>
      </article>
    </Density>
  )
}
