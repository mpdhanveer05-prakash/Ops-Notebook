import type { Metadata } from "next"
import * as React from "react"
import Link from "next/link"
import { SITE } from "@/lib/site"

export const metadata: Metadata = {
  title: "Contact",
  description: `Get in touch with the ${SITE.name} team.`,
}

function GmailIcon() {
  return (
    <svg width="96" height="96" viewBox="0 0 96 96" fill="none" xmlns="http://www.w3.org/2000/svg" aria-hidden="true">
      <defs>
        <filter id="gmail-shadow" x="-20%" y="-20%" width="140%" height="140%">
          <feDropShadow dx="0" dy="5" stdDeviation="7" floodColor="#B31412" floodOpacity="0.3" />
        </filter>
      </defs>
      {/* 3-D depth block (the "side" of the button) */}
      <rect x="8" y="14" width="80" height="68" rx="10" fill="#B31412" />
      {/* Front face */}
      <rect x="8" y="8" width="80" height="68" rx="10" fill="#ffffff" filter="url(#gmail-shadow)" />
      {/* Red top/side bar */}
      <rect x="8" y="8" width="80" height="22" rx="10" fill="#EA4335" />
      <rect x="8" y="20" width="80" height="10" fill="#EA4335" />
      {/* Envelope flap — M-shape */}
      <polyline points="8,30 48,58 88,30" fill="none" stroke="#ffffff" strokeWidth="4.5" strokeLinejoin="round" />
      {/* Blue left wing */}
      <polygon points="8,30 8,76 36,55" fill="#4285F4" />
      {/* Green right wing */}
      <polygon points="88,30 88,76 60,55" fill="#34A853" />
      {/* Yellow bottom fill */}
      <polygon points="8,76 88,76 60,55 48,64 36,55" fill="#FBBC04" />
    </svg>
  )
}

function LinkedInIcon() {
  return (
    <svg width="96" height="96" viewBox="0 0 96 96" fill="none" xmlns="http://www.w3.org/2000/svg" aria-hidden="true">
      <defs>
        <filter id="li-shadow" x="-20%" y="-20%" width="140%" height="140%">
          <feDropShadow dx="0" dy="5" stdDeviation="7" floodColor="#003F72" floodOpacity="0.4" />
        </filter>
        <linearGradient id="li-face" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0%" stopColor="#0E76A8" />
          <stop offset="100%" stopColor="#0A66C2" />
        </linearGradient>
      </defs>
      {/* 3-D depth block */}
      <rect x="8" y="14" width="80" height="74" rx="12" fill="#004182" />
      {/* Front face */}
      <rect x="8" y="8" width="80" height="74" rx="12" fill="url(#li-face)" filter="url(#li-shadow)" />
      {/* dot above "l" */}
      <circle cx="30" cy="29" r="6" fill="white" />
      {/* l stem */}
      <rect x="24" y="38" width="12" height="32" rx="2" fill="white" />
      {/* n — left stem */}
      <rect x="43" y="38" width="12" height="32" rx="2" fill="white" />
      {/* n — right stem */}
      <rect x="70" y="38" width="12" height="32" rx="2" fill="white" />
      {/* n — arch */}
      <path d="M55 46 Q55 38 65 38 Q82 38 82 52 L82 70" stroke="white" strokeWidth="12" fill="none" strokeLinecap="round" strokeLinejoin="round" />
    </svg>
  )
}

function InstagramIcon() {
  return (
    <svg width="96" height="96" viewBox="0 0 96 96" fill="none" xmlns="http://www.w3.org/2000/svg" aria-hidden="true">
      <defs>
        <filter id="ig-shadow" x="-20%" y="-20%" width="140%" height="140%">
          <feDropShadow dx="0" dy="5" stdDeviation="7" floodColor="#8A2BE2" floodOpacity="0.35" />
        </filter>
        <linearGradient id="ig-grad" x1="0" y1="1" x2="1" y2="0">
          <stop offset="0%" stopColor="#f9ce34" />
          <stop offset="30%" stopColor="#ee2a7b" />
          <stop offset="70%" stopColor="#c13584" />
          <stop offset="100%" stopColor="#6228d7" />
        </linearGradient>
        <linearGradient id="ig-depth" x1="0" y1="0" x2="1" y2="1">
          <stop offset="0%" stopColor="#8a0a5e" />
          <stop offset="100%" stopColor="#3a0d80" />
        </linearGradient>
      </defs>
      {/* 3-D depth block */}
      <rect x="8" y="14" width="80" height="74" rx="16" fill="url(#ig-depth)" />
      {/* Front face */}
      <rect x="8" y="8" width="80" height="74" rx="16" fill="url(#ig-grad)" filter="url(#ig-shadow)" />
      {/* Camera body outline */}
      <rect x="22" y="23" width="52" height="44" rx="12" fill="none" stroke="white" strokeWidth="5" />
      {/* Lens ring */}
      <circle cx="48" cy="45" r="13" fill="none" stroke="white" strokeWidth="5" />
      {/* Lens core */}
      <circle cx="48" cy="45" r="5.5" fill="white" fillOpacity="0.9" />
      {/* Viewfinder dot */}
      <circle cx="67.5" cy="27" r="3.5" fill="white" />
    </svg>
  )
}

const contacts = [
  {
    id: "gmail",
    label: "Gmail",
    href: "mailto:aiwithdhanveer@gmail.com",
    description: "aiwithdhanveer@gmail.com",
    cta: "Send email",
    icon: <GmailIcon />,
  },
  {
    id: "linkedin",
    label: "LinkedIn",
    href: "https://www.linkedin.com/in/mpdhanveerprakash/",
    description: "linkedin.com/in/mpdhanveerprakash",
    cta: "View profile",
    icon: <LinkedInIcon />,
  },
  {
    id: "instagram",
    label: "Instagram",
    href: "https://www.instagram.com/aiwithdhanveer?hvrq=cmNnNXgyNnM2Zw%3D%3D&utm_source=qr",
    description: "@aiwithdhanveer",
    cta: "Follow",
    icon: <InstagramIcon />,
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
              <div style={{ lineHeight: 0 }}>{c.icon}</div>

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
