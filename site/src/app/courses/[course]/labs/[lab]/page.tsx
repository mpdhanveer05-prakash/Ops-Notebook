import fs from "node:fs"
import path from "node:path"

import type { Metadata } from "next"
import Link from "next/link"
import { notFound } from "next/navigation"

import { Badge } from "@/components/ui/badge"
import { Lettering } from "@/components/ui/lettering"
import { Density } from "@/components/site/density"
import { MermaidDiagrams } from "@/components/site/mermaid-diagrams"
import { AnalyticsEvent } from "@/components/site/analytics-event"
import { courseBySlug, courses, labDir, lessonHref, lessonsOf, renderMarkdownFile } from "@/lib/curriculum"

export function generateStaticParams() {
  return courses.flatMap((c) =>
    lessonsOf(c)
      .filter((l) => l.lab && (() => { const d = labDir(c, l.lab!.id); return d && fs.existsSync(path.join(d, "README.md")) })())
      .map((l) => ({ course: c.slug, lab: `lab${l.lab!.id.split("-LAB")[1]}` }))
  )
}

export const dynamicParams = false

function resolve(p: { course: string; lab: string }) {
  const c = courseBySlug.get(p.course)
  if (!c) return undefined
  const labId = `${c.id}-${p.lab.toUpperCase()}`
  const lesson = lessonsOf(c).find((l) => l.lab?.id === labId)
  const dir = labDir(c, labId)
  if (!lesson || !dir || !fs.existsSync(path.join(dir, "README.md"))) return undefined
  const meta = fs.existsSync(path.join(dir, "lab.yaml")) ? fs.readFileSync(path.join(dir, "lab.yaml"), "utf8") : ""
  const automation = meta.match(/^automation:\s*(\w+)/m)?.[1]
  return { c, lesson, dir, automation }
}

export async function generateMetadata({ params }: PageProps<"/courses/[course]/labs/[lab]">): Promise<Metadata> {
  const r = resolve(await params)
  return r ? { title: `${r.lesson.lab!.id} ${r.lesson.lab!.title}` } : {}
}

export default async function LabPage({ params }: PageProps<"/courses/[course]/labs/[lab]">) {
  const r = resolve(await params)
  if (!r) notFound()
  const rendered = renderMarkdownFile(path.join(r.dir, "README.md"), r.c)
  const lab = r.lesson.lab!
  return (
    <Density value="compact">
      <div className="page-content" style={{ paddingTop: "clamp(40px,6cqi,72px)", paddingBottom: "clamp(40px,6cqi,72px)" }}>
      <AnalyticsEvent event="lab_opened" props={{ course_id: r.c.id, lab_id: lab.id }} />
      <article className="grid gap-6 [&>*]:min-w-0">
        <p className="font-mono text-sm text-pencil-text">
          <Link href={lessonHref(r.lesson.id)} className="hover:underline">
            ← {r.lesson.id} {r.lesson.title}
          </Link>
        </p>
        <Lettering as="h1" size="sm" className="break-words">
          {lab.title}
        </Lettering>
        <div className="flex flex-wrap gap-1.5">
          <Badge variant="outline">{lab.id}</Badge>
          <Badge variant="outline">{lab.tier}</Badge>
          <Badge variant="outline">{lab.cost}</Badge>
          {r.automation && <Badge variant="secondary">check: {r.automation === "full" ? "automatic (check.sh)" : r.automation}</Badge>}
        </div>
        <div className="lesson-prose" dangerouslySetInnerHTML={{ __html: rendered.html }} />
        {rendered.hasDiagram && <MermaidDiagrams />}
      </article>
      </div>
    </Density>
  )
}
