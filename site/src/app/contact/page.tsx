import type { Metadata } from "next"
import * as React from "react"
import { SITE } from "@/lib/site"
import { ContactCards } from "@/components/site/contact-cards"

export const metadata: Metadata = {
  title: "Contact",
  description: `Get in touch with the ${SITE.name} team.`,
}


export default function ContactPage() {
  return (
    <div style={{ maxWidth: 800, margin: "0 auto", padding: "clamp(48px,8cqi,96px) 20px" }}>
      <style>{`.contact-card:hover{border-color:var(--ll-ink)!important;transform:translateY(-3px);box-shadow:0 10px 28px rgba(0,0,0,0.1)}`}</style>

      {/* Header */}
      <div style={{ display: "grid", gap: 16, marginBottom: "clamp(48px,8cqi,80px)" }}>
        <p
          style={{
            fontFamily: "var(--font-mono)",
            fontSize: 12,
            fontWeight: 500,
            letterSpacing: "0.08em",
            textTransform: "uppercase",
            color: "var(--ll-marker)",
            margin: 0,
          }}
        >
          Get in touch
        </p>
        <h1
          style={{
            fontFamily: "var(--font-serif)",
            fontWeight: 600,
            fontSize: "clamp(36px,6cqi,60px)",
            lineHeight: 1.05,
            letterSpacing: "-0.025em",
            color: "var(--ll-ink)",
            margin: 0,
            textWrap: "balance",
          } as React.CSSProperties}
        >
          Say hello
        </h1>
        <p
          style={{
            fontFamily: "var(--font-text)",
            fontSize: "clamp(16px,2cqi,18px)",
            lineHeight: 1.6,
            color: "var(--ll-ink-soft)",
            maxWidth: "52ch",
            margin: 0,
          }}
        >
          Questions, feedback, or just want to connect — reach out through any of the channels below.
        </p>
      </div>

      {/* Contact cards */}
      <ContactCards />
    </div>
  )
}
