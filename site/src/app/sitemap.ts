import type { MetadataRoute } from "next"

export const dynamic = "force-static"

import { careerPaths, courses, lessonSlug, lessonsOf } from "@/lib/curriculum"
import { modules } from "@/lib/data"

const BASE = process.env.NEXT_PUBLIC_SITE_URL ?? "https://ops-notebook.pages.dev"
const url = (path: string) => `${BASE}${path}`

export default function sitemap(): MetadataRoute.Sitemap {
  const built = new Date()

  const staticPages: MetadataRoute.Sitemap = [
    { url: url("/"),          priority: 1.0,  changeFrequency: "weekly"  as const },
    { url: url("/courses/"),  priority: 0.9,  changeFrequency: "weekly"  as const },
    { url: url("/paths/"),    priority: 0.9,  changeFrequency: "weekly"  as const },
    { url: url("/catalog/"),  priority: 0.8,  changeFrequency: "weekly"  as const },
    { url: url("/progress/"), priority: 0.5,  changeFrequency: "monthly" as const },
    { url: url("/modules/"),  priority: 0.7,  changeFrequency: "weekly"  as const },
    { url: url("/contact/"),  priority: 0.4,  changeFrequency: "yearly"  as const },
  ].map((e) => ({ ...e, lastModified: built }))

  const coursePages: MetadataRoute.Sitemap = courses.map((c) => ({
    url: url(`/courses/${c.slug}/`),
    lastModified: built,
    priority: 0.8,
    changeFrequency: "monthly" as const,
  }))

  const lessonPages: MetadataRoute.Sitemap = courses.flatMap((c) =>
    lessonsOf(c).map((l) => ({
      url: url(`/courses/${c.slug}/${lessonSlug(l.id)}/`),
      lastModified: built,
      priority: 0.7,
      changeFrequency: "monthly" as const,
    }))
  )

  const pathPages: MetadataRoute.Sitemap = Object.keys(careerPaths).map((key) => ({
    url: url(`/paths/${key}/`),
    lastModified: built,
    priority: 0.8,
    changeFrequency: "monthly" as const,
  }))

  const modulePages: MetadataRoute.Sitemap = modules.map((m) => ({
    url: url(`/modules/${m.slug}/`),
    lastModified: built,
    priority: 0.6,
    changeFrequency: "monthly" as const,
  }))

  return [...staticPages, ...coursePages, ...lessonPages, ...pathPages, ...modulePages]
}
