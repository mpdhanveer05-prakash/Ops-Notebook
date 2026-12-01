"use client"

import * as React from "react"
import Link from "next/link"
import { Button } from "@/components/ui/button"
import { track, EVENTS } from "@/lib/analytics"

interface NavLesson {
  id: string
  title: string
  href: string
}

export function LessonNavButtons({
  prev,
  next,
  currentId,
  courseCode,
}: {
  prev?: NavLesson
  next?: NavLesson
  currentId: string
  courseCode: string
}) {
  return (
    <nav aria-label="Lesson navigation" className="flex flex-col gap-3 sm:flex-row sm:flex-wrap sm:justify-between">
      {prev ? (
        <Button variant="outline" asChild className="w-full whitespace-normal text-left sm:w-auto sm:whitespace-nowrap sm:text-center">
          <Link
            href={prev.href}
            onClick={() => track(EVENTS.LESSON_NAVIGATED, { from_lesson_id: currentId, to_lesson_id: prev.id, direction: "prev", course_id: courseCode })}
          >
            ← {prev.title}
          </Link>
        </Button>
      ) : (
        <span className="hidden sm:block" />
      )}
      {next && (
        <Button asChild size="lg" className="w-full whitespace-normal text-right sm:w-auto sm:whitespace-nowrap sm:text-center sm:ml-auto">
          <Link
            href={next.href}
            onClick={() => track(EVENTS.LESSON_NAVIGATED, { from_lesson_id: currentId, to_lesson_id: next.id, direction: "next", course_id: courseCode })}
          >
            {next.title} →
          </Link>
        </Button>
      )}
    </nav>
  )
}
