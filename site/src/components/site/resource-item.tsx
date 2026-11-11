import { Badge } from "@/components/ui/badge"
import { Collapsible, CollapsibleContent, CollapsibleTrigger } from "@/components/ui/collapsible"
import { Icon } from "@/components/ui/icon"
import { Item, ItemActions, ItemContent, ItemDescription, ItemTitle } from "@/components/ui/item"
import { DoneCheckbox } from "@/components/site/progress-controls"
import type { Resource } from "@/lib/data"

const TYPE_ICON: Record<string, string> = {
  DOC: "file",
  BOOK: "bookmark",
  PAPER: "file",
  STD: "flag",
  COURSE: "list",
  LAB: "terminal",
  REPO: "code",
  BLOG: "globe",
  VIDEO: "video",
  CONF: "video",
  TUT: "pencil",
  REF: "info",
  COMM: "users",
  ROAD: "map",
  PROJ: "clipboard",
}

export function ResourceItem({ r, index }: { r: Resource; index?: number }) {
  return (
    <Item variant="outline" size="sm" className="items-start" data-resource={r.key}>
      <ItemContent className="min-w-0 gap-1.5">
        <ItemTitle className="flex flex-wrap items-baseline gap-x-2">
          {index !== undefined && <span className="font-mono text-xs text-pencil-text">{String(index).padStart(2, "0")}</span>}
          <Icon name={TYPE_ICON[r.typeCode] ?? "file"} aria-hidden className="translate-y-0.5" />
          <a href={r.url} target="_blank" rel="noopener noreferrer" className="text-link hover:text-link-hover hover:underline">
            {r.name}
            <span className="sr-only"> (opens in a new tab)</span>
          </a>
        </ItemTitle>
        <ItemDescription className="prose-text text-sm">
          {r.publisher} — {r.why}
        </ItemDescription>
        <div className="flex flex-wrap gap-1.5" data-pagefind-ignore>
          <Badge variant="outline" size="sm">{r.type}</Badge>
          <Badge variant="outline" size="sm">{r.level}</Badge>
          <Badge variant="outline" size="sm">{r.nature}</Badge>
          <Badge variant={r.free ? "secondary" : "outline"} size="sm">{r.cost}</Badge>
          {r.handsOn && <Badge variant="secondary" size="sm">Hands-on</Badge>}
          {r.registration === "Yes" && <Badge variant="outline" size="sm">Sign-up needed</Badge>}
        </div>
        <Collapsible>
          <CollapsibleTrigger className="font-hand text-sm text-link hover:text-link-hover">More about this resource</CollapsibleTrigger>
          <CollapsibleContent>
            <dl className="prose-text mt-2 grid gap-1.5 text-sm sm:grid-cols-[10rem_1fr]">
              <dt className="font-semibold">You will learn</dt>
              <dd>{r.outcomes}</dd>
              <dt className="font-semibold">Prerequisites</dt>
              <dd>{r.prerequisites || "None"}</dd>
              <dt className="font-semibold">Stage</dt>
              <dd>{r.stageLabel}</dd>
              {r.note && (
                <>
                  <dt className="font-semibold">Notes</dt>
                  <dd>{r.note}</dd>
                </>
              )}
              <dt className="font-semibold">Verified</dt>
              <dd>
                {r.verifiedDate || "n/a"} · {r.verification.method || "n/a"}
                {r.verification.evidence ? ` · “${r.verification.evidence}”` : ""}
              </dd>
            </dl>
          </CollapsibleContent>
        </Collapsible>
      </ItemContent>
      <ItemActions>
        <DoneCheckbox resourceKey={r.key} name={r.name} />
      </ItemActions>
    </Item>
  )
}
