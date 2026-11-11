// Site identity. The name is a placeholder until a final name is chosen (plan §10, decision 1).
export const SITE = {
  name: "Ops Notebook",
  tagline: "Free, verified, in-order learning for DevOps, SRE, Cloud and Platform Engineering.",
  repoUrl: "",
}

export const NAV = [
  { href: "/", label: "Home", icon: "house" },
  { href: "/courses/", label: "Courses", icon: "list" },
  { href: "/paths/", label: "Career paths", icon: "map" },
  { href: "/catalog/", label: "Resource library", icon: "table" },
] as const
