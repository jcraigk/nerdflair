import type { Register } from 'claude-code'

import { LONG, MEDIUM, SHORT } from './footer-phrases'

// Function hooks, loaded alongside the command hooks in hooks.json. Claude Code
// builds without hooks modules skip this file and keep their default footer.

type TurnStats = {
  durationMs: number
  costUsd?: number
  outputTokens?: number
  apiMs: number
}

const SHORT_TURN_MS = 30_000
const LONG_TURN_MS = 300_000
// A footer and its turn report the same duration; allow for rounding.
const MATCH_MS = 1_500
const KEEP_TURNS = 50

// The session's cost so far, or undefined where the host keeps none or the
// read fails: the footer then leaves the cost out.
const sessionCost = async ($: { session: { usage: () => Promise<{ cost?: { usd: number } }> } }) => {
  try {
    return (await $.session.usage()).cost?.usd
  } catch {
    return undefined
  }
}

// Same footer, same phrase: pick by the footer's id, so a redraw (scroll,
// resize) never reshuffles it.
const hash = (text: string) => {
  let h = 0
  for (const char of text) h = (h * 31 + (char.codePointAt(0) ?? 0)) >>> 0
  return h
}

export const phraseFor = (requestId: string, durationMs: number) => {
  const phrases = durationMs < SHORT_TURN_MS ? SHORT : durationMs < LONG_TURN_MS ? MEDIUM : LONG
  return phrases[hash(requestId) % phrases.length] ?? 'Worked'
}

const formatTokens = (n: number) =>
  n >= 1_000_000 ? `${(n / 1_000_000).toFixed(1)}M` : n >= 1_000 ? `${(n / 1_000).toFixed(1)}k` : `${n}`

// "$0.38 · 4.2k tokens · 61 tok/s", leaving out what the turn can't say:
// a cost under a cent, no tokens, or under a second of API time.
export const formatStats = ({ costUsd, outputTokens, apiMs }: TurnStats) => {
  const parts: string[] = []
  if (costUsd !== undefined && costUsd >= 0.005) parts.push(`$${costUsd.toFixed(2)}`)
  if (outputTokens) {
    parts.push(`${formatTokens(outputTokens)} tokens`)
    if (apiMs >= 1_000) parts.push(`${Math.round(outputTokens / (apiMs / 1_000))} tok/s`)
  }
  return parts.join(' · ')
}

export const register: Register = on => {
  // Per main-loop turn: the session's cost when it started and the time its
  // API requests took. Module state, so a reload forgets it and older footers
  // fall back to the phrase alone.
  const costAtStart = new Map<string, number | undefined>()
  const apiMs = new Map<string, number>()
  const finished: TurnStats[] = []
  const footerStats = new Map<string, TurnStats>()

  on('turn.start', async ($, e, next) => {
    if (e.agentId === undefined) costAtStart.set(e.turnId, await sessionCost($))
    return next(e)
  })

  on('turn.step', async function* ($, e, next) {
    if (e.agentId !== undefined) return yield* next(e)
    const startedAt = await $.clock.now()
    const result = yield* next(e)
    apiMs.set(e.turnId, (apiMs.get(e.turnId) ?? 0) + (await $.clock.now()) - startedAt)
    return result
  })

  on('turn.complete', async ($, e, next) => {
    const result = await next(e)
    if (e.agentId !== undefined) return result

    const before = costAtStart.get(e.turnId)
    const after = await sessionCost($)
    finished.push({
      durationMs: e.durationMs,
      costUsd: before !== undefined && after !== undefined ? after - before : undefined,
      outputTokens: e.usage?.output_tokens,
      apiMs: apiMs.get(e.turnId) ?? 0,
    })
    if (finished.length > KEEP_TURNS) finished.shift()
    costAtStart.delete(e.turnId)
    apiMs.delete(e.turnId)
    // The footer may have drawn before the turn's figures were in.
    $.ui.invalidate('ui.render')
    return result
  })

  // A footer takes the newest finished turn with its duration, once.
  const statsFor = (requestId: string, durationMs: number) => {
    const known = footerStats.get(requestId)
    if (known) return known
    const taken = new Set(footerStats.values())
    for (const turn of [...finished].reverse()) {
      if (!taken.has(turn) && Math.abs(turn.durationMs - durationMs) <= MATCH_MS) {
        footerStats.set(requestId, turn)
        return turn
      }
    }
    return undefined
  }

  // "Chugged an estus flask for 1m 4s · $0.38 · 4.2k tokens · 61 tok/s":
  // Claude Code still draws its own line with our phrase as the word, and the
  // figures sit beside it. The waiting-on-agents text is left alone.
  on('ui.render', { component: 'TurnDuration' }, async ($, e, next) => {
    if (e.props.waitingFor) return next(e)

    const line = await next({ ...e, props: { ...e.props, word: phraseFor(e.requestId, e.props.durationMs) } })
    const stats = statsFor(e.requestId, e.props.durationMs)
    const figures = stats ? formatStats(stats) : ''
    if (!figures) return line

    const { Box, Text } = $.ui.resolve(e)
    return (
      <Box flexDirection="row">
        {line}
        <Text dimColor>{` · ${figures}`}</Text>
      </Box>
    )
  })
}
