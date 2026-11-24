import type { Metadata } from "next"
import Link from "next/link"

import { Badge } from "@/components/ui/badge"
import { LessonsProgress } from "@/components/site/curriculum-controls"
import { Density } from "@/components/site/density"
import { PARTS, courses, lessonsOf, totals, writtenCount } from "@/lib/curriculum"

export const metadata: Metadata = {
  title: "Courses",
  description: "Twenty-eight original courses from computer basics to production engineering.",
}

export default function CoursesPage() {
  const t = totals()
  return (
    <Density value="compact">
      <div className="grid gap-10 [&>*]:min-w-0">
        <header className="grid gap-3 [&>*]:min-w-0">
          <h1 className="font-serif text-5xl font-bold leading-tight tracking-tight text-balance text-ink break-words">
            Courses
          </h1>
          <p className="prose-text max-w-3xl text-ink-soft">
            {t.courses} courses in six parts, {t.lessons} lessons and {t.labs} hands-on labs, about {t.hours} hours of study. Every course
            is written by us; external resources are optional further reading. {t.written} lessons are published so far; the rest show
            their full syllabus while they are being written.
          </p>
        </header>
        {Object.entries(PARTS).map(([part, name]) => {
          const list = courses.filter((c) => c.part === part)
          return (
            <section key={part} aria-labelledby={`part-${part}`} className="grid gap-4 [&>*]:min-w-0">
              <h2 id={`part-${part}`} className="font-serif text-2xl font-bold text-ink">
                Part {part}: {name}
              </h2>
              <div className="grid gap-4 md:grid-cols-2">
                {list.map((c) => {
                  const ids = lessonsOf(c).map((l) => l.id)
                  const w = writtenCount(c)
                  return (
                    <div key={c.id} className="rounded-lg border border-pencil-mark bg-slip p-5 flex flex-col gap-3">
                      <h3 className="font-serif text-lg font-semibold text-ink leading-snug">
                        <Link href={`/courses/${c.slug}/`} className="hover:underline">
                          <span className="font-mono text-xs text-pencil-text">{c.id}</span>{" "}
                          {c.syllabus.title}
                        </Link>
                      </h3>
                      <div className="flex flex-wrap gap-1.5">
                        <Badge variant="outline" size="sm">
                          {c.syllabus.entry_level} → {c.syllabus.exit_level}
                        </Badge>
                        <Badge variant="outline" size="sm">{ids.length} lessons</Badge>
                        <Badge variant="outline" size="sm">~{c.syllabus.estimated_hours} h</Badge>
                        <Badge variant={w ? "secondary" : "outline"} size="sm">
                          {w ? `${w} published` : "in development"}
                        </Badge>
                      </div>
                      <p className="prose-text line-clamp-3 text-sm text-ink-soft">{c.syllabus.summary}</p>
                      <LessonsProgress ids={ids} label="Your progress" />
                    </div>
                  )
                })}
              </div>
            </section>
          )
        })}
      </div>
    </Density>
  )
}
