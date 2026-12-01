// Site identity. The name is a placeholder until a final name is chosen (plan §10, decision 1).
export const SITE = {
  name: "Ops Notebook",
  tagline: "Free, verified, in-order learning for DevOps, SRE, Cloud and Platform Engineering.",
  repoUrl: "https://github.com/mpdhanveer05-prakash/Ops-Notebook",
  githubUrl: "https://github.com/mpdhanveer05-prakash",
}

export const NAV = [
  { href: "/courses/", label: "Courses", icon: "list" },
  { href: "/paths/", label: "Paths", icon: "map" },
  { href: "/catalog/", label: "Catalog", icon: "table" },
  { href: "/progress/", label: "Progress", icon: "chart" },
  { href: "/contact/", label: "Contact", icon: "mail" },
] as const
