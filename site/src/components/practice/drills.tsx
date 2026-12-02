"use client"

// Browser drills (Browser_Practice_Strategy.md §5): generated questions, instant feedback, no servers.
// Every generator returns the question, the accepted answers and a worked explanation.
import * as React from "react"

import { Button } from "@/components/ui/button"
import { Input } from "@/components/ui/input"

export interface Question {
  prompt: string
  /** accepted answers after normalisation */
  answers: string[]
  explain: string
  /** hint shown under the input, e.g. the expected format */
  format?: string
}

type Generator = () => Question

const rnd = (min: number, max: number) => Math.floor(Math.random() * (max - min + 1)) + min
const pick = <T,>(xs: readonly T[]) => xs[rnd(0, xs.length - 1)]
const norm = (s: string) => s.trim().toLowerCase().replace(/\s+/g, "").replace(/,/g, "").replace(/^0x/, "").replace(/^0b/, "")

// ---------------------------------------------------------------- DRILL-NUMBERS

const toBin8 = (n: number) => n.toString(2).padStart(8, "0")
const numberGenerators: Generator[] = [
  () => {
    const n = rnd(1, 255)
    return {
      prompt: `Write ${n} (decimal) as an 8-bit binary number.`,
      answers: [toBin8(n), n.toString(2)],
      format: "e.g. 01001101",
      explain: `Go down the place values 128, 64, 32, 16, 8, 4, 2, 1 and write 1 where the value fits: ${n} = ${toBin8(n)}.`,
    }
  },
  () => {
    const n = rnd(1, 255)
    return {
      prompt: `What is the binary number ${toBin8(n)} in decimal?`,
      answers: [String(n)],
      explain: `Add the place values of the 1 bits: ${toBin8(n)
        .split("")
        .map((b, i) => (b === "1" ? 2 ** (7 - i) : 0))
        .filter(Boolean)
        .join(" + ")} = ${n}.`,
    }
  },
  () => {
    const n = rnd(0, 255)
    const h = n.toString(16).toUpperCase().padStart(2, "0")
    return {
      prompt: `Write ${n} (decimal) in hexadecimal (two digits).`,
      answers: [h.toLowerCase(), n.toString(16)],
      format: "e.g. 4D",
      explain: `${n} ÷ 16 = ${Math.floor(n / 16)} remainder ${n % 16}, so the digits are ${h[0]} and ${h[1]}: 0x${h}.`,
    }
  },
  () => {
    const n = rnd(0, 255)
    const h = n.toString(16).toUpperCase().padStart(2, "0")
    return {
      prompt: `What is 0x${h} in decimal?`,
      answers: [String(n)],
      explain: `0x${h} = ${parseInt(h[0], 16)} × 16 + ${parseInt(h[1], 16)} = ${n}.`,
    }
  },
  () => {
    const tb = pick([1, 2, 4, 8, 12, 16])
    const gib = Math.round((tb * 1e12) / 2 ** 30)
    return {
      prompt: `A disk is sold as ${tb} TB (decimal). How many GiB does that make, to the nearest whole number?`,
      answers: [String(gib)],
      explain: `${tb} × 10¹² bytes ÷ 1,073,741,824 bytes per GiB ≈ ${gib} GiB. Nothing is missing; the units differ.`,
    }
  },
  () => {
    const mbps = pick([40, 80, 100, 200, 300, 500, 1000])
    const mbs = mbps / 8
    return {
      prompt: `A connection is ${mbps} Mbps. What is the best-case download speed in megabytes per second?`,
      answers: [String(mbs), mbs.toFixed(1)],
      explain: `Network speeds are in bits per second; divide by 8: ${mbps} ÷ 8 = ${mbs} MB/s.`,
    }
  },
]

// ---------------------------------------------------------------- DRILL-SUBNET (IPv4)

const ipToInt = (ip: number[]) => ((ip[0] << 24) | (ip[1] << 16) | (ip[2] << 8) | ip[3]) >>> 0
const intToIp = (n: number) => [n >>> 24, (n >>> 16) & 255, (n >>> 8) & 255, n & 255].join(".")
const maskOf = (prefix: number) => (prefix === 0 ? 0 : (0xffffffff << (32 - prefix)) >>> 0)
function randomHost(): { ip: number; prefix: number } {
  const first = pick([10, 172, 192])
  const second = first === 172 ? rnd(16, 31) : first === 192 ? 168 : rnd(0, 255)
  return { ip: ipToInt([first, second, rnd(0, 255), rnd(1, 254)]), prefix: rnd(16, 30) }
}
const subnetGenerators: Generator[] = [
  () => {
    const { ip, prefix } = randomHost()
    const net = (ip & maskOf(prefix)) >>> 0
    return {
      prompt: `What is the network address of ${intToIp(ip)}/${prefix}?`,
      answers: [intToIp(net)],
      format: "dotted decimal, e.g. 10.1.2.0",
      explain: `AND the address with the mask ${intToIp(maskOf(prefix))}: network = ${intToIp(net)}.`,
    }
  },
  () => {
    const { ip, prefix } = randomHost()
    const bc = ((ip & maskOf(prefix)) | (~maskOf(prefix) >>> 0)) >>> 0
    return {
      prompt: `What is the broadcast address of ${intToIp(ip)}/${prefix}?`,
      answers: [intToIp(bc)],
      format: "dotted decimal",
      explain: `Set every host bit to 1: network ${intToIp((ip & maskOf(prefix)) >>> 0)} with all ${32 - prefix} host bits on gives ${intToIp(bc)}.`,
    }
  },
  () => {
    const prefix = rnd(16, 30)
    const hosts = 2 ** (32 - prefix) - 2
    return {
      prompt: `How many usable host addresses does a /${prefix} IPv4 subnet have?`,
      answers: [String(hosts)],
      explain: `2^(32 − ${prefix}) − 2 = ${2 ** (32 - prefix)} − 2 = ${hosts}. The network and broadcast addresses can't be assigned to hosts.`,
    }
  },
  () => {
    const prefix = rnd(16, 30)
    return {
      prompt: `Write the subnet mask for /${prefix} in dotted decimal.`,
      answers: [intToIp(maskOf(prefix))],
      format: "e.g. 255.255.255.0",
      explain: `${prefix} one-bits followed by ${32 - prefix} zero-bits: ${intToIp(maskOf(prefix))}.`,
    }
  },
  () => {
    const need = pick([10, 25, 50, 60, 100, 200, 500, 1000, 2000])
    let prefix = 30
    while (2 ** (32 - prefix) - 2 < need) prefix--
    return {
      prompt: `What is the longest prefix (smallest subnet) that fits ${need} hosts?`,
      answers: [`/${prefix}`, String(prefix)],
      format: "e.g. /26",
      explain: `/${prefix} gives ${2 ** (32 - prefix) - 2} usable hosts; /${prefix + 1} would give only ${2 ** (32 - prefix - 1) - 2}.`,
    }
  },
]

// ---------------------------------------------------------------- DRILL-SLO

const round1 = (n: number) => Math.round(n * 10) / 10
const accept = (n: number) => [...new Set([String(round1(n)), String(Math.round(n)), n.toFixed(1)])]
const TARGETS = [99, 99.5, 99.9, 99.95, 99.99] as const
const sloGenerators: Generator[] = [
  () => {
    const t = pick(TARGETS)
    const days = pick([28, 30])
    const minutes = (1 - t / 100) * days * 24 * 60
    return {
      prompt: `An SLO of ${t}% availability over ${days} days allows how many minutes of downtime? (one decimal place)`,
      answers: accept(minutes),
      explain: `Error budget = (1 − ${t / 100}) × ${days} days × 1,440 min/day = ${round1(minutes)} minutes.`,
    }
  },
  () => {
    const t = pick(TARGETS)
    const requests = pick([1_000_000, 2_500_000, 10_000_000, 40_000_000])
    const allowed = (1 - t / 100) * requests
    return {
      prompt: `orders-api will serve ${requests.toLocaleString("en")} requests this month. With a ${t}% success SLO, how many failed requests are allowed?`,
      answers: accept(allowed),
      explain: `Allowed failures = (1 − ${t / 100}) × ${requests.toLocaleString("en")} = ${Math.round(allowed).toLocaleString("en")}.`,
    }
  },
  () => {
    const t = pick([99, 99.5, 99.9] as const)
    const budget = 100 - t
    const errorRate = round1(budget * pick([1, 2, 5, 10, 14.4]))
    const burn = errorRate / budget
    return {
      prompt: `The SLO is ${t}%. Over the last hour ${errorRate}% of requests failed. What is the burn rate?`,
      answers: accept(burn),
      explain: `Burn rate = observed error rate ÷ error budget = ${errorRate}% ÷ ${round1(budget)}% = ${round1(burn)}. At 1 the budget lasts exactly the SLO window.`,
    }
  },
  () => {
    const burn = pick([1, 2, 3, 6, 10, 14.4])
    const days = 30
    const left = days / burn
    return {
      prompt: `A 30-day error budget is burning at a constant rate of ${burn}. How many days until it is used up? (one decimal place)`,
      answers: accept(left),
      explain: `Days left = window ÷ burn rate = ${days} ÷ ${burn} = ${round1(left)} days.`,
    }
  },
]

export const DRILLS: Record<string, { title: string; generators: Generator[] }> = {
  "DRILL-NUMBERS": { title: "Binary, hex and units", generators: numberGenerators },
  "DRILL-SUBNET": { title: "IPv4 subnetting", generators: subnetGenerators },
  "DRILL-SLO": { title: "SLO and error-budget", generators: sloGenerators },
}

export function Drill({ engine }: { engine: string }) {
  const drill = DRILLS[engine]
  const [q, setQ] = React.useState<Question | null>(null)
  const [answer, setAnswer] = React.useState("")
  const [result, setResult] = React.useState<"right" | "wrong" | null>(null)
  const [score, setScore] = React.useState({ right: 0, total: 0 })
  const id = React.useId()

  const next = React.useCallback(() => {
    if (!drill) return
    setQ(pick(drill.generators)())
    setAnswer("")
    setResult(null)
  }, [drill])

  if (!drill) return null
  if (!q) {
    return (
      <Button type="button" onClick={next} className="w-full whitespace-normal">
        Start the {drill.title.toLowerCase()} drill
      </Button>
    )
  }
  const check = (e: React.FormEvent) => {
    e.preventDefault()
    if (result) return next()
    const ok = q.answers.map(norm).includes(norm(answer.replace(/^\//, "/")))
    setResult(ok ? "right" : "wrong")
    setScore((s) => ({ right: s.right + (ok ? 1 : 0), total: s.total + 1 }))
  }
  return (
    <form onSubmit={check} className="grid gap-3" aria-live="polite">
      <label htmlFor={id} className="prose-text font-semibold">
        {q.prompt}
      </label>
      <div className="flex flex-wrap items-center gap-2">
        <Input
          id={id}
          value={answer}
          onChange={(e) => setAnswer(e.target.value)}
          autoComplete="off"
          spellCheck={false}
          className="max-w-xs font-mono"
          disabled={result !== null}
        />
        <Button type="submit">{result ? "Next question" : "Check"}</Button>
      </div>
      {q.format && !result && <p className="text-sm text-pencil-text">Format: {q.format}</p>}
      {result && (
        <p className={result === "right" ? "prose-text text-check-ink" : "prose-text text-check-no"}>
          <strong>{result === "right" ? "Correct." : `Not quite: the answer is ${q.answers[0]}.`}</strong> {q.explain}
        </p>
      )}
      <p className="font-mono text-xs text-pencil-text">
        Score this session: {score.right} / {score.total}
      </p>
    </form>
  )
}
