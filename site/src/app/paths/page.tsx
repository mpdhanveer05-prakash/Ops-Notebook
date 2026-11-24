import type { Metadata } from "next"
import Link from "next/link"

import { Density } from "@/components/site/density"
import { careerPaths, courses } from "@/lib/curriculum"

export const metadata: Metadata = { title: "Career paths", description: "Seven career paths built from the same shared courses." }

export default function PathsPage() {
  return (
    <Density value="comfortable">
      <div className="grid gap-8 [&>*]:min-w-0">
        <header className="grid gap-3 [&>*]:min-w-0">
          <h1 className="font-serif text-5xl font-bold leading-tight tracking-tight text-balance text-ink break-words">
            Career paths
          </h1>
          <p className="prose-text max-w-3xl text-ink-soft">
            Every path starts with the same foundations, then adds the courses that role needs. Switching paths never loses progress: the
            courses are shared. Hours are honest estimates for a beginner and exclude projects.
          </p>
        </header>
        <div className="grid gap-5 md:grid-cols-2">
          {Object.entries(careerPaths).map(([key, name]) => {
            const core = courses.filter((c) => c.paths[key] === "core")
            const hasChoice = courses.some((c) => c.paths[key] === "choice")
            const hours = core.reduce((s, c) => s + c.syllabus.estimated_hours, 0) + (hasChoice ? (courses.find((c) => c.id === "C17")?.syllabus.estimated_hours ?? 0) : 0)
            return (
              <div key={key} className="rounded-lg border border-pencil-mark bg-slip p-6 flex flex-col gap-3">
                <h2 className="font-serif text-xl font-semibold text-ink">
                  <Link href={`/paths/${key}/`} className="hover:underline">
                    {name}
                  </Link>
                </h2>
                <div className="prose-text grid gap-1 text-sm">
                  <p className="text-ink-soft">
                    {core.length} core courses{hasChoice ? " + one cloud" : ""} · about {hours} hours
                  </p>
                  <Link href={`/paths/${key}/`} className="text-link hover:underline font-medium">
                    See the path →
                  </Link>
                </div>
              </div>
            )
          })}
        </div>
      </div>
    </Density>
  )
}
