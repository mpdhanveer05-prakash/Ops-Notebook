"use client"

import * as React from "react"
import Link from "next/link"
import { track, EVENTS } from "@/lib/analytics"

const contacts = [
  {
    id: "gmail",
    label: "Gmail",
    href: "mailto:aiwithdhanveer@gmail.com",
    description: "aiwithdhanveer@gmail.com",
    cta: "Send email",
    logo: "/social-logos/gmail.jpg",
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
    id: "github",
    label: "GitHub",
    href: "https://github.com/mpdhanveer05-prakash",
    description: "github.com/mpdhanveer05-prakash",
    cta: "View repos",
    logo: "/social-logos/github.svg",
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

export function ContactCards() {
  return (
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
          onClick={() => track(EVENTS.CONTACT_CLICKED, { destination: c.id })}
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
  )
}
