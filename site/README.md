# Ops Notebook: website

Static website for the DevOps / SRE / Cloud / Platform Engineering research library in this repository.
Plan: [`../WEBSITE_IMPLEMENTATION_PLAN.md`](../WEBSITE_IMPLEMENTATION_PLAN.md). UI: Looseleaf (see [`LOOSELEAF.md`](LOOSELEAF.md)).
"Ops Notebook" is a placeholder name.

## Stack

Next.js 16 (App Router, `output: "export"`) · React 19 · Tailwind CSS v4 · shadcn CLI + Looseleaf · Zod · Pagefind.
No backend and no accounts: learner progress lives in the browser's `localStorage`.

## Commands (run in `site/`)

```bash
npm install
npm run data        # regenerate src/data/*.json from ../00_Master_Research/_build (Python 3)
npm run dev         # dev server on http://localhost:3000 (search is unavailable in dev)
npm run build       # static export to out/, then the Windows prefetch fix and the Pagefind index
npm run serve       # serve out/ on http://localhost:4173 (search works here)
npm run lint
npm run typecheck
```

## Data flow

```
00_Master_Research/_build/*.py, *.json
        │  export_site_data.py   (also run by build_all.py)
        ▼
site/src/data/*.json  ──►  src/lib/data.ts (Zod validation + referential checks at build time)
```

- Python stays the single source of truth; never hand-edit `src/data/`.
- Progress is keyed by each resource's stable `key` (e.g. `k8s_docs`), not by display IDs like `M08-001`,
  which can shift when a resource is swapped from the reserve.
- `next build` fails if any JSON is malformed or if a module, path or project points at an unknown resource.

## Layout

```
src/app/                 routes: /, /modules/, /modules/[slug]/, /catalog/
src/components/site/     our components (shell, density, resource item, catalog table, search, settings)
src/components/ui/       Looseleaf (vendored)
src/lib/data.ts          typed data access
src/lib/progress.ts      localStorage progress store (+ sync-file merge helpers for Phase 1)
src/lib/settings.ts      theme (notebook / night) and "calm everywhere" density
src/styles/site.css      Night desk theme, prose font
scripts/fix-export-windows.mjs   Next 16 static-export workaround (no-op on Linux)
```

## Known issues

- **Windows builds:** Next 16 writes segment-prefetch files into nested folders on Windows, so client
  navigation prefetches 404. `postbuild` runs `scripts/fix-export-windows.mjs` to flatten them. CI builds on Linux.
- **Page weight:** see `LOOSELEAF.md`, under Open items.
