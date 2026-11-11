# Looseleaf in this project

Looseleaf (https://kevintngo.github.io/looseleaf/, MIT licence, by Kevin T. Ngo) is a hand-drawn
component registry for shadcn/ui. The shadcn CLI copies its source into this repo, so the code is ours
to read and change. It is not an npm dependency that updates on its own.

## Snapshot

- **Pulled:** 2026-11-11, registry `https://kevintngo.github.io/looseleaf/r/{name}.json`
- **Registered in:** `components.json` → `registries["@looseleaf"]`
- **Installed one by one** (not the `@looseleaf/looseleaf` bundle): theme, fonts, and the Phase 0-1 parts in
  plan §5A.6, plus the `sidebar-16` block (which brings `sidebar-shared`).

## Where things live

| Path | What | Lint |
|---|---|---|
| `src/components/ui/` | Looseleaf components | vendored, not linted |
| `src/components/blocks/` | Looseleaf blocks (`sidebar-shared` is used by the app shell) | vendored, not linted |
| `src/lib/ink/` | The drawing engine, recipes, art and baked textures | vendored, not linted |
| `src/hooks/` | Looseleaf hooks | vendored, not linted |
| `src/components/site/` | **Our** compositions (shell, resource item, catalog, search...) | linted |
| `src/styles/site.css` | **Our** tokens: the "Night desk" dark theme and prose font | — |

Never edit our own logic into `src/components/ui/`. Wrap or compose in `src/components/site/` so a
re-pull cannot overwrite it.

## Local changes to upstream behaviour

1. **Fonts are self-hosted.** The ink engine loads Kevin Sans from `kevintngo.github.io` at runtime
   unless the page already has it (`src/lib/ink/react/defs.tsx`, `ensureInkFonts`). We serve the CSS and
   `.woff2` files from `public/fonts/kevin-sans/`, and the root layout links them with `data-ll-fonts`,
   which makes the engine skip its remote fetch. No request leaves the site.
2. **Dark theme.** Looseleaf ships only the light "Notebook" theme. `src/styles/site.css` adds
   `html[data-theme="night"]` by overriding the base `--ll-*` colours. First pass: contrast still
   needs checking component by component.

## Open items

- **Kevin Sans licence:** no licence file is published next to the font files. Confirm with the
  author (or the repo licence) that redistribution is covered before launch.
- **Weight:** the engine plus baked paper textures (base64 PNGs) cost about 600 KB of gzipped JS per page,
  and drawn SVG makes module pages about 900 KB of HTML (about 280 KB gzipped). See the Phase 0 results
  in `../WEBSITE_IMPLEMENTATION_PLAN.md`.

## Updating

```bash
npx shadcn@latest add @looseleaf/<name>            # add a new part
npx shadcn@latest add @looseleaf/<name> --overwrite # re-pull one part (review the diff first)
```

After a re-pull: run `npm run lint && npm run typecheck && npm run build`, check `git diff src/lib/ink/react/defs.tsx`
still respects `data-ll-fonts`, and update the snapshot date above.
