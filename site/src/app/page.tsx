import Link from "next/link"

import { Button } from "@/components/ui/button"
import { Highlight } from "@/components/ui/highlight"
import { H2 } from "@/components/ui/typography"
import { Density } from "@/components/site/density"
import { PARTS, careerPaths, courses, lessonHref, totals } from "@/lib/curriculum"
import { stats } from "@/lib/data"
import { SITE } from "@/lib/site"

export default function HomePage() {
  const t = totals()
  const first = courses[0]
  const counts = [
    { n: t.courses, label: "original courses" },
    { n: t.lessons, label: "lessons designed" },
    { n: t.labs, label: "hands-on labs" },
    { n: t.browser, label: "lessons with browser practice" },
  ]
  return (
    <Density value="comfortable">
      <div className="grid gap-14 [&>*]:min-w-0">
        <section className="grid gap-5 pt-4 [&>*]:min-w-0">
          <p className="font-mono text-sm text-pencil-text">DEVOPS · SRE · CLOUD · PLATFORM · DEVSECOPS · INFRASTRUCTURE</p>
          <h1 className="font-serif text-6xl font-bold leading-tight tracking-tight text-balance text-ink break-words">
            {SITE.name}
          </h1>
          <p className="prose-text max-w-2xl text-lg">
            Learn infrastructure engineering <Highlight>from zero to job-ready, for free</Highlight>. Original lessons that explain how
            things work, labs you actually run, and troubleshooting from deliberately broken systems. The order follows what{" "}
            {stats.postings} real job postings ask for.
          </p>
          <div className="flex flex-wrap gap-3">
            <Button asChild size="lg">
              <Link href={lessonHref(first.syllabus.modules[0].lessons[0].id)}>Start lesson 1</Link>
            </Button>
            <Button asChild size="lg" variant="outline">
              <Link href="/paths/">Choose a career path</Link>
            </Button>
          </div>
          <p className="text-sm text-pencil-text">
            {t.written} of {t.lessons} lessons published so far; every course shows its full syllabus while it is being written.
          </p>
        </section>

        <section aria-label="By the numbers" className="grid grid-cols-2 gap-4 md:grid-cols-4">
          {counts.map((c) => (
            <div key={c.label} className="rounded-lg border border-pencil-mark bg-slip flex flex-col gap-1 p-6">
              <span className="font-mono text-3xl text-ink">{c.n}</span>
              <span className="text-sm text-ink-soft">{c.label}</span>
            </div>
          ))}
        </section>

        <section aria-labelledby="paths" className="grid gap-4">
          <H2 id="paths">Pick the work you want to do</H2>
          <div className="flex flex-wrap gap-3">
            {Object.entries(careerPaths).map(([k, name]) => (
              <Button key={k} asChild variant="outline">
                <Link href={`/paths/${k}/`}>{name}</Link>
              </Button>
            ))}
          </div>
        </section>

        <section aria-labelledby="curriculum" className="grid gap-5 [&>*]:min-w-0">
          <H2 id="curriculum">The curriculum</H2>
          <div className="grid gap-5 md:grid-cols-2">
            {Object.entries(PARTS).map(([part, name]) => (
              <div key={part} className="rounded-lg border border-pencil-mark bg-slip p-6 flex flex-col gap-3">
                <h3 className="font-serif text-lg font-semibold text-ink">
                  Part {part}: {name}
                </h3>
                <ul className="grid gap-1">
                  {courses
                    .filter((c) => c.part === part)
                    .map((c) => (
                      <li key={c.id}>
                        <Link href={`/courses/${c.slug}/`} className="text-sm hover:underline text-ink-soft hover:text-ink">
                          <span className="font-mono text-xs text-pencil-text">{c.id}</span> {c.syllabus.title}
                        </Link>
                      </li>
                    ))}
                </ul>
              </div>
            ))}
          </div>
        </section>

        <p className="text-sm text-pencil-text">
          Built on {stats.core_verified} independently verified free resources (see the{" "}
          <Link href="/catalog/" className="underline">
            resource library
          </Link>
          ). Progress is saved in your browser only.
        </p>
      </div>
    </Density>
  )
}
