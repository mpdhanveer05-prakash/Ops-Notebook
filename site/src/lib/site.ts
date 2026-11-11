// Site identity. The name is a placeholder until a final name is chosen (plan §10, decision 1).
export const SITE = {
  name: "Ops Notebook",
  tagline: "Free, verified, in-order learning for DevOps, SRE, Cloud and Platform Engineering.",
  repoUrl: "",
}

export const NAV = [
  { href: "/", label: "Home", icon: "house" },
  { href: "/modules/", label: "Modules", icon: "list" },
  { href: "/catalog/", label: "Catalog", icon: "table" },
] as const
