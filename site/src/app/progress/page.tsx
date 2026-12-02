import { StudyLog } from "@/components/site/study-log"
import { WeeklyPlan } from "@/components/site/weekly-plan"
import { SkillMap } from "@/components/site/skill-map"

export const metadata = {
  title: "My Progress | Ops Notebook",
  description: "Your study log, weekly plan, and skill map — stored only in this browser.",
}

export default function ProgressPage() {
  return (
    <main style={{ maxWidth: 1240, margin: "0 auto", padding: "clamp(40px,6cqi,72px) clamp(16px,3cqi,40px) clamp(48px,6cqi,80px)" }}>
      {/* Header */}
      <div style={{ marginBottom: 32 }}>
        <div style={{
          fontFamily: "var(--font-mono)",
          fontWeight: 500,
          fontSize: 12,
          letterSpacing: "0.08em",
          textTransform: "uppercase",
          color: "var(--ll-marker)",
          marginBottom: 8,
        }}>
          My progress
        </div>
        <h1 style={{
          fontFamily: "var(--font-serif)",
          fontWeight: 600,
          fontSize: "clamp(26px, 3.6cqi, 34px)",
          letterSpacing: "-0.015em",
          lineHeight: 1.15,
          color: "var(--ll-ink)",
          marginBottom: 8,
        }}>
          Your study, in this browser
        </h1>
        <p style={{
          fontFamily: "var(--font-text)",
          fontSize: 14,
          color: "var(--ll-ink-soft)",
          margin: 0,
        }}>
          Stored only here. Nothing is sent anywhere.
        </p>
      </div>

      {/* Study Log + Weekly Plan grid */}
      <div style={{
        display: "grid",
        gridTemplateColumns: "repeat(auto-fit,minmax(min(100%,480px),1fr))",
        gap: 24,
        marginBottom: 24,
        alignItems: "start",
      }}>
        <StudyLog />
        <WeeklyPlan />
      </div>

      {/* Skill Map (full width) */}
      <SkillMap />
    </main>
  )
}
