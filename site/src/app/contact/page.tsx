import type { Metadata } from "next"
import * as React from "react"
import Link from "next/link"
import { SITE } from "@/lib/site"

export const metadata: Metadata = {
  title: "Contact",
  description: `Get in touch with the ${SITE.name} team.`,
}

const contacts = [
  {
    id: "gmail",
    label: "Gmail",
    href: "mailto:aiwithdhanveer@gmail.com",
    description: "aiwithdhanveer@gmail.com",
    cta: "Send email",
    logo: "/social-logos/gmail.jpg",
    // The stock JPG has a small watermark at bottom-left; shift the focal point
    // slightly up so only the Google G is visible at display size.
    logoPosition: "center 42%",
  },
  {
    id: "linkedin",
    label: "LinkedIn",
    href: "https://www.linkedin.com/in/mpdhanveerprakash/",
    description: "linkedin.com/in/mpdhanveerprakash",
    cta: "View profile",
    logo: "/social-logos/linkedin.jpg",
    logoPosition: "center center",
  },
  {
    id: "instagram",
    label: "Instagram",
    href: "https://www.instagram.com/aiwithdhanveer?hvrq=cmNnNXgyNnM2Zw%3D%3D&utm_source=qr",
    description: "@aiwithdhanveer",
    cta: "Follow",
    logo: "/social-logos/instagram.jpg",
    logoPosition: "center center",
  },
] as const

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
      <div
        style={{
          display: "grid",
          gridTemplateColumns: "repeat(auto-fit, minmax(min(220px, 100%), 1fr))",
          gap: 24,
        }}
      >
        {contacts.map((c) => (
          <Link
            key={c.id}
            href={c.href}
            aria-label={`${c.label} — ${c.description}`}
            target={c.href.startsWith("mailto:") ? undefined : "_blank"}
            rel={c.href.startsWith("mailto:") ? undefined : "noopener noreferrer"}
            style={{ textDecoration: "none" }}
          >
            <div
              className="contact-card"
              style={{
                background: "var(--ll-slip)",
                border: "1px solid var(--ll-pencil-mark)",
                borderRadius: 12,
                padding: "32px 24px 28px",
                display: "flex",
                flexDirection: "column",
                alignItems: "center",
                gap: 16,
                textAlign: "center",
                transition: "border-color 0.15s, transform 0.15s, box-shadow 0.15s",
              }}
            >
              {/* 96×96 clipping box — border-radius matches the logo's own rounded-square shape */}
              <div
                style={{
                  width: 96,
                  height: 96,
                  borderRadius: 22,
                  overflow: "hidden",
                  flexShrink: 0,
                }}
              >
                {/* eslint-disable-next-line @next/next/no-img-element */}
                <img
                  src={c.logo}
                  alt={c.label}
                  width={96}
                  height={96}
                  style={{
                    display: "block",
                    width: "100%",
                    height: "100%",
                    objectFit: "cover",
                    objectPosition: c.logoPosition,
                  }}
                  loading="lazy"
                  decoding="async"
                />
              </div>

              <div style={{ display: "grid", gap: 4 }}>
                <span
                  style={{
                    fontFamily: "var(--font-serif)",
                    fontWeight: 600,
                    fontSize: 20,
                    color: "var(--ll-ink)",
                  }}
                >
                  {c.label}
                </span>
                <span
                  style={{
                    fontFamily: "var(--font-mono)",
                    fontSize: 12,
                    color: "var(--ll-ink-soft)",
                    wordBreak: "break-all",
                  }}
                >
                  {c.description}
                </span>
              </div>

              <span
                style={{
                  fontFamily: "var(--font-text)",
                  fontSize: 13.5,
                  fontWeight: 500,
                  color: "var(--ll-marker)",
                  borderBottom: "1px solid var(--ll-marker)",
                  paddingBottom: 1,
                }}
              >
                {c.cta} →
              </span>
            </div>
          </Link>
        ))}
      </div>
    </div>
  )
}
