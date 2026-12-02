import type { Metadata } from "next"
import Link from "next/link"
import { notFound } from "next/navigation"

import { Alert, AlertDescription } from "@/components/ui/alert"
import { Lettering } from "@/components/ui/lettering"
import { Density } from "@/components/site/density"
import { courseBySlug, courses, exerciseFile, findLesson, lessonHref, lessonSlug, lessonsOf, renderMarkdownFile } from "@/lib/curriculum"

const DOCS = { answers: "Knowledge check answers", hints: "Assignment hints", solution: "Assignment reference solution" } as const
type Doc = keyof typeof DOCS

export function generateStaticParams() {
  return courses.flatMap((c) =>
    lessonsOf(c).flatMap((l) =>
      (Object.keys(DOCS) as Doc[]).filter((d) => exerciseFile(c, l.id, d)).map((d) => ({ course: c.slug, lesson: lessonSlug(l.id), doc: d }))
    )
  )
}

export const dynamicParams = false

function resolve(p: { course: string; lesson: string; doc: string }) {
  const c = courseBySlug.get(p.course)
  if (!c || !(p.doc in DOCS)) return undefined
  const found = findLesson(`${c.id}-${p.lesson.toUpperCase()}`)
  const file = found && exerciseFile(c, found.lesson.id, p.doc as Doc)
  return found && file ? { c, lesson: found.lesson, doc: p.doc as Doc, file } : undefined
}

export async function generateMetadata({ params }: PageProps<"/courses/[course]/[lesson]/[doc]">): Promise<Metadata> {
  const r = resolve(await params)
  return r ? { title: `${r.lesson.id} ${DOCS[r.doc]}`, robots: { index: false } } : {}
}

export default async function ExercisePage({ params }: PageProps<"/courses/[course]/[lesson]/[doc]">) {
  const r = resolve(await params)
  if (!r) notFound()
  const rendered = renderMarkdownFile(r.file, r.c)
  return (
    <Density value="compact">
      <div className="page-content" style={{ paddingTop: "clamp(40px,6cqi,72px)", paddingBottom: "clamp(40px,6cqi,72px)" }}>
      <article className="grid gap-6 [&>*]:min-w-0">
        <p className="font-mono text-sm text-pencil-text">
          <Link href={lessonHref(r.lesson.id)} className="hover:underline">
            ← {r.lesson.id} {r.lesson.title}
          </Link>
        </p>
        <Lettering as="h1" size="sm" className="break-words">
          {DOCS[r.doc]}
        </Lettering>
        {r.doc !== "answers" && (
          <Alert variant="note">
            <AlertDescription className="prose-text text-sm">
              Try the assignment on your own first. {r.doc === "solution" ? "Open the solution only after you have a complete answer." : "Open one hint at a time."}
            </AlertDescription>
          </Alert>
        )}
        <div className="lesson-prose" dangerouslySetInnerHTML={{ __html: rendered.html }} />
      </article>
      </div>
    </Density>
  )
}
