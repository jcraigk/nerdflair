// What the footer knows about one finished main-loop turn.
export type TurnStats = {
  durationMs: number
  costUsd?: number
  // Everything sent to the model over the turn's requests, cached or not.
  inputTokens?: number
  outputTokens?: number
  apiMs: number
  palette: Palette
}

// The footer's icons: the status line's Nerd Font glyphs where it has them.
export const ICONS = {
  coins: '\u{F0695}', // nf-md-circle_multiple_outline: tokens
  // Small triangles from the text font, not Nerd Font arrows: Claude Code
  // gives those two cells, and the terminal then draws them oversized.
  up: '\u25B4', // sent to the model
  down: '\u25BE', // written by the model
  watch: '\u{F051B}', // nf-md-timer_outline: how long
  dollar: '\u{F155}', // nf-fa-dollar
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

// "900", "4.2k", "85k", "1.2M": one decimal only while it says something.
const formatTokens = (n: number) => {
  if (n >= 1_000_000) return `${(n / 1_000_000).toFixed(1)}M`
  if (n >= 10_000) return `${Math.round(n / 1_000)}k`
  if (n >= 1_000) return `${(n / 1_000).toFixed(1)}k`
  return `${n}`
}

// Time and cost take the status line's own colors for them (its MAUVE and
// COST_GREEN in scripts/statusline.sh), tokens a steel teal of the same
// weight, in each nerdflair palette.
export type Palette = 'vibrant' | 'muted' | 'mono'
type Tone = 'time' | 'cost' | 'tokens'
export const PALETTES: Record<Palette, Record<Tone, string>> = {
  vibrant: { time: '#91829b', cost: '#5a7852', tokens: '#5f8c96' },
  muted: { time: '#8c8796', cost: '#788776', tokens: '#7a8c90' },
  mono: { time: '#8c8c8c', cost: '#969696', tokens: '#919191' },
}
export const toPalette = (name: unknown): Palette => (name === 'muted' || name === 'mono' ? name : 'vibrant')

export type FooterPart = { tone: Tone; text: string }

// The footer's figures, in the order the status line's third row has them
// (tokens, then time, then cost), leaving out what the turn can't say: a cost
// under a cent, no tokens, or a speed too noisy to mean anything.
export const footerParts = (durationMs: number, stats: TurnStats): FooterPart[] => {
  const { costUsd, inputTokens, outputTokens, apiMs } = stats
  const parts: FooterPart[] = []
  const tokens: string[] = []
  if (inputTokens) tokens.push(`${formatTokens(inputTokens)}${ICONS.up}`)
  if (outputTokens) tokens.push(`${formatTokens(outputTokens)}${ICONS.down}`)
  if (outputTokens && outputTokens >= MIN_TOKENS_FOR_SPEED && apiMs >= 1_000) {
    tokens.push(`${Math.round(outputTokens / (apiMs / 1_000))}/s`)
  }
  if (tokens.length > 0) parts.push({ tone: 'tokens', text: `${ICONS.coins} ${tokens.join(' ')}` })
  parts.push({ tone: 'time', text: `${ICONS.watch} ${formatDuration(durationMs)}` })
  if (costUsd !== undefined && costUsd >= 0.005) parts.push({ tone: 'cost', text: `${ICONS.dollar}${costUsd.toFixed(2)}` })
  return parts
}

// Parts sit two spaces apart, as the status line's segments do:
// "✻ <coins> 85k<up> 4.2k<down> 61/s  <watch> 1m 24s  <dollar>0.38".
export const PART_GAP = '  '
