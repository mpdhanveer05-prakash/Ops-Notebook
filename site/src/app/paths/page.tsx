import type { Metadata } from "next"
import Link from "next/link"

import { IndexCard, IndexCardContent, IndexCardHeader, IndexCardTitle } from "@/components/ui/index-card"
import { Lettering } from "@/components/ui/lettering"
import { Density } from "@/components/site/density"
import { careerPaths, courses } from "@/lib/curriculum"

export const metadata: Metadata = { title: "Career paths", description: "Seven career paths built from the same shared courses." }

export default function PathsPage() {
  return (
    <Density value="comfortable">
      <div className="grid gap-8 [&>*]:min-w-0">
        <header className="grid gap-3 [&>*]:min-w-0">
          <Lettering as="h1" size="md" className="break-words">
            Career paths
          </Lettering>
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
              <IndexCard key={key} seed={key} className="max-w-none">
                <IndexCardHeader>
                  <IndexCardTitle>
                    <Link href={`/paths/${key}/`} className="hover:underline">
                      {name}
                    </Link>
                  </IndexCardTitle>
                </IndexCardHeader>
                <IndexCardContent className="prose-text grid gap-1 text-sm">
                  <p>
                    {core.length} core courses{hasChoice ? " + one cloud" : ""} · about {hours} hours
                  </p>
                  <Link href={`/paths/${key}/`} className="font-hand text-link hover:underline">
                    See the path →
                  </Link>
                </IndexCardContent>
              </IndexCard>
            )
          })}
        </div>
      </div>
    </Density>
  )
}
