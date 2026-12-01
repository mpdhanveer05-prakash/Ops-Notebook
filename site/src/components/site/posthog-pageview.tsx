"use client"

import { usePathname } from "next/navigation"
import { useEffect } from "react"
import { trackPageview } from "@/lib/analytics"

export function PostHogPageview() {
  const pathname = usePathname()
  useEffect(() => {
    trackPageview()
  }, [pathname])
  return null
}
