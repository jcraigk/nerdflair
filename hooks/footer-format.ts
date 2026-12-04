// What the footer knows about one finished main-loop turn.
export type TurnStats = {
  durationMs: number
  doneAt: string
  costUsd?: number
  // Everything sent to the model over the turn's requests, cached or not.
  inputTokens?: number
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

// "12:03am", "1:05pm", in the machine's own time zone.
export const formatClock = (ms: number) => {
  const at = new Date(ms)
  const hours = at.getHours()
  const minutes = String(at.getMinutes()).padStart(2, '0')
  return `${hours % 12 || 12}:${minutes}${hours < 12 ? 'am' : 'pm'}`
}

// "900", "4.2k", "85k", "1.2M": one decimal only while it says something.
const formatTokens = (n: number) => {
  if (n >= 1_000_000) return `${(n / 1_000_000).toFixed(1)}M`
  if (n >= 10_000) return `${Math.round(n / 1_000)}k`
  if (n >= 1_000) return `${(n / 1_000).toFixed(1)}k`
  return `${n}`
}

// "$0.38 · 85k in · 4.2k out · 61 tok/s", leaving out what the turn can't
// say: a cost under a cent, no tokens, or a speed too noisy to mean anything.
export const formatStats = ({ costUsd, inputTokens, outputTokens, apiMs }: TurnStats) => {
  const parts: string[] = []
  if (costUsd !== undefined && costUsd >= 0.005) parts.push(`$${costUsd.toFixed(2)}`)
  if (inputTokens) parts.push(`${formatTokens(inputTokens)} in`)
  if (outputTokens) {
    parts.push(`${formatTokens(outputTokens)} out`)
    if (outputTokens >= MIN_TOKENS_FOR_SPEED && apiMs >= 1_000) {
      parts.push(`${Math.round(outputTokens / (apiMs / 1_000))} tok/s`)
    }
  }
  return parts.join(' · ')
}

// The whole footer, in Claude Code's words with the figures after:
// "✻ Worked for 1m 4s til 11:46pm · $0.38 · 85k in · 4.2k out · 61 tok/s".
export const footerLine = (durationMs: number, stats: TurnStats) =>
  [`✻ Worked for ${formatDuration(durationMs)} til ${stats.doneAt}`, formatStats(stats)].filter(Boolean).join(' · ')
