// Typed, validated access to the JSON exported by 00_Master_Research/_build/export_site_data.py.
// Parsing happens at build time (server components), so malformed data fails `next build`.
import "server-only"

import { z } from "zod"

import modulesJson from "@/data/modules.json"
import pathsJson from "@/data/paths.json"
import projectsJson from "@/data/projects.json"
import resourcesJson from "@/data/resources.json"
import statsJson from "@/data/stats.json"
import deprecationsJson from "@/data/deprecations.json"

const Resource = z.object({
  key: z.string().min(1),
  id: z.string().regex(/^M\d{2}-\d{3}$/).nullable(),
  inCore: z.boolean(),
  name: z.string().min(1),
  url: z.string().url(),
  publisher: z.string(),
  typeCode: z.string(),
  type: z.string(),
  tech: z.string(),
  related: z.array(z.string()),
  careers: z.array(z.string()),
  levelCode: z.string(),
  level: z.string(),
  levelOrder: z.number(),
  prerequisites: z.string(),
  natureCode: z.enum(["T", "P", "C"]),
  nature: z.string(),
  costCode: z.string(),
  cost: z.string(),
  free: z.boolean(),
  registration: z.string(),
  handsOn: z.boolean(),
  certification: z.string(),
  outcomes: z.string(),
  why: z.string(),
  topics: z.array(z.string()),
  stage: z.tuple([z.number(), z.number()]),
  stageLabel: z.string(),
  module: z.string().regex(/^\d{2}$/),
  also: z.array(z.string()),
  status: z.string(),
  verifiedDate: z.string(),
  verification: z.object({
    method: z.string(),
    evidence: z.string(),
    httpStatus: z.union([z.number(), z.string()]).nullable().optional(),
    finalUrl: z.string().nullable(),
  }),
  note: z.string(),
})
export type Resource = z.infer<typeof Resource>

const Module = z.object({
  id: z.string().regex(/^\d{2}$/),
  slug: z.string(),
  title: z.string(),
  zone: z.string().nullable(),
  overview: z.string(),
  concepts: z.array(z.string()),
  resources: z.array(z.string()),
  alsoRelevant: z.array(z.string()),
  exercises: z.array(z.string()),
  projects: z.array(z.string()),
  career: z.string(),
  coreVsOptional: z.string(),
  deprecations: z.array(z.string()),
})
export type Module = z.infer<typeof Module>

const Modules = z.object({
  zones: z.array(z.object({ id: z.string(), title: z.string(), modules: z.array(z.string()) })),
  modules: z.array(Module),
  names: z.record(z.string(), z.string()),
})

const Path = z.object({
  slug: z.string(),
  title: z.string(),
  summary: z.string(),
  core: z.string(),
  optional: z.string(),
  stages: z.array(
    z.object({
      number: z.number(),
      title: z.string(),
      focus: z.string(),
      resources: z.array(z.string()),
      projects: z.array(z.string()),
      exitCriteria: z.string(),
    })
  ),
})
export type Path = z.infer<typeof Path>

const Project = z.object({
  id: z.string().regex(/^[BIA]\d+$/),
  level: z.string(),
  title: z.string(),
  skills: z.string(),
  refs: z.array(z.string()),
  examples: z.array(z.string()),
  build: z.string(),
  time: z.string(),
  cost: z.string(),
  value: z.string(),
}).passthrough()
export type Project = z.infer<typeof Project>

const Stats = z.object({
  core_verified: z.number(),
  extra_verified: z.number(),
  free_fully: z.number(),
  paths: z.number(),
  projects: z.number(),
  postings: z.number(),
  lastVerified: z.string(),
}).passthrough()

const Deprecation = z.object({
  id: z.string(),
  technology: z.string(),
  category: z.string(),
  change: z.string(),
  status: z.string(),
  effective: z.string().nullable().optional(),
  announced: z.string().nullable().optional(),
  replacement_or_action: z.string().nullable().optional(),
  source_url: z.string().nullable().optional(),
}).passthrough()
export type Deprecation = z.infer<typeof Deprecation>

function parse<T>(schema: z.ZodType<T>, data: unknown, file: string): T {
  const r = schema.safeParse(data)
  if (!r.success) {
    throw new Error(`Invalid site data in src/data/${file}:\n${z.prettifyError(r.error)}`)
  }
  return r.data
}

export const resources = parse(z.array(Resource), resourcesJson, "resources.json")
export const coreResources = resources.filter((r) => r.inCore)
export const modulesData = parse(Modules, modulesJson, "modules.json")
export const modules = modulesData.modules
export const zones = modulesData.zones
export const paths = parse(z.object({ paths: z.array(Path), levels: z.array(z.object({ level: z.string(), expectation: z.string() })) }), pathsJson, "paths.json")
export const projects = parse(z.array(Project), projectsJson, "projects.json")
export const stats = parse(Stats, statsJson, "stats.json")
export const deprecations = parse(z.object({ changes: z.array(Deprecation) }).passthrough(), deprecationsJson, "deprecations.json").changes
export const deprecationById = new Map(deprecations.map((d) => [d.id, d]))
export const projectById = new Map(projects.map((p) => [p.id, p]))

export const resourceByKey = new Map(resources.map((r) => [r.key, r]))
export const moduleById = new Map(modules.map((m) => [m.id, m]))

// Referential integrity: every key a module, path or project points at must exist.
const missing: string[] = []
for (const m of modules) for (const k of [...m.resources, ...m.alsoRelevant]) if (!resourceByKey.has(k)) missing.push(`module ${m.id}: ${k}`)
for (const p of paths.paths) for (const s of p.stages) for (const k of s.resources) if (!resourceByKey.has(k)) missing.push(`path ${p.slug} stage ${s.number}: ${k}`)
for (const p of projects) for (const k of [...p.refs, ...p.examples]) if (!resourceByKey.has(k)) missing.push(`project ${p.id}: ${k}`)
if (missing.length) throw new Error(`Site data references unknown resource keys:\n${missing.join("\n")}`)
if (coreResources.length !== stats.core_verified) {
  throw new Error(`resources.json has ${coreResources.length} core resources but stats.json says ${stats.core_verified}`)
}

export function getModuleBySlug(slug: string) {
  return modules.find((m) => m.slug === slug)
}

/** Fields the catalog table needs on the client; keeps the shipped payload small. */
export type CatalogRow = Pick<
  Resource,
  "key" | "id" | "name" | "url" | "publisher" | "type" | "level" | "levelOrder" | "nature" | "cost" | "free" | "handsOn" | "module" | "careers" | "stage" | "tech"
>

export function catalogRows(): CatalogRow[] {
  return coreResources.map(({ key, id, name, url, publisher, type, level, levelOrder, nature, cost, free, handsOn, module, careers, stage, tech }) => ({
    key, id, name, url, publisher, type, level, levelOrder, nature, cost, free, handsOn, module, careers, stage, tech,
  }))
}
