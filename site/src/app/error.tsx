"use client"

import Link from "next/link"
import { useEffect } from "react"

import { Button } from "@/components/ui/button"

export default function Error({ error, reset }: { error: Error & { digest?: string }; reset: () => void }) {
  useEffect(() => {
    console.error(error)
  }, [error])

  return (
    <div className="page-content grid justify-items-start gap-4 py-14">
      <span
        style={{
          fontFamily: "var(--font-mono)",
          fontSize: 56,
          fontWeight: 600,
          lineHeight: 1,
          letterSpacing: "-0.03em",
          color: "var(--ll-ink)",
        }}
      >
        500
      </span>
      <p style={{ fontFamily: "var(--font-text)", fontSize: 16, color: "var(--ll-ink-soft)", margin: 0 }}>
        Something went wrong on this page.
      </p>
      <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
        <Button onClick={reset}>Try again</Button>
        <Button variant="outline" asChild>
          <Link href="/">Back to the start</Link>
        </Button>
      </div>
      {error.digest && (
        <p style={{ fontFamily: "var(--font-mono)", fontSize: 11, color: "var(--ll-ink-muted)", margin: 0 }}>
          Error ID: {error.digest}
        </p>
      )}
    </div>
  )
}
