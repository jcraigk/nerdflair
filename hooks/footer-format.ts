// What the footer knows about one finished main-loop turn.
export type TurnStats = {
  durationMs: number
  doneAt: string
  costUsd?: number
  outputTokens?: number
  apiMs: number
}

// Below this many output tokens, the wait for the first token swamps the
// speed (5 tokens over 2.5s reads as 2 tok/s), so it is left out.
const MIN_TOKENS_FOR_SPEED = 100

// As Claude Code writes a turn's length: "9s", "1m 5s", "1h 2m 5s".
export const formatDuration = (ms: number) => {
  const total = Math.floor(ms / 1_000)
  const h = Math.floor(total / 3_600)
  const m = Math.floor((total % 3_600) / 60)
  const s = total % 60
  if (h > 0) return `${h}h ${m}m ${s}s`
  if (m > 0) return `${m}m ${s}s`
  return `${s}s`
}

// "11:46 PM", in the machine's own locale and time zone.
export const formatClock = (ms: number) =>
  new Date(ms).toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' })

const formatTokens = (n: number) =>
  n >= 1_000_000 ? `${(n / 1_000_000).toFixed(1)}M` : n >= 1_000 ? `${(n / 1_000).toFixed(1)}k` : `${n}`

// "$0.38 · 4.2k tokens · 61 tok/s", leaving out what the turn can't say:
// a cost under a cent, no tokens, or a speed too noisy to mean anything.
export const formatStats = ({ costUsd, outputTokens, apiMs }: TurnStats) => {
  const parts: string[] = []
  if (costUsd !== undefined && costUsd >= 0.005) parts.push(`$${costUsd.toFixed(2)}`)
  if (outputTokens) {
    parts.push(`${formatTokens(outputTokens)} tokens`)
    if (outputTokens >= MIN_TOKENS_FOR_SPEED && apiMs >= 1_000) {
      parts.push(`${Math.round(outputTokens / (apiMs / 1_000))} tok/s`)
    }
  }
  return parts.join(' · ')
}

// The whole footer, in Claude Code's words with the figures after:
// "✻ Worked for 1m 4s · 11:46 PM · $0.38 · 4.2k tokens · 61 tok/s".
export const footerLine = (durationMs: number, stats: TurnStats) =>
  [`✻ Worked for ${formatDuration(durationMs)}`, stats.doneAt, formatStats(stats)].filter(Boolean).join(' · ')
