import type { Register } from 'claude-code'

import { footerLine, formatClock, phraseFor, type TurnStats } from './footer-format'

// Function hooks, loaded alongside the command hooks in hooks.json. Claude Code
// builds without hooks modules skip this file and keep their default footer.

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

export const register: Register = on => {
  // Per main-loop turn: the session's cost when it started and the time its
  // API requests took. Module state, so a reload forgets it and older footers
  // fall back to Claude Code's own line.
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
      doneAt: formatClock(await $.clock.now()),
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

  // With the turn's figures, draw the whole footer so they follow the text:
  // Claude Code's own line fills the row, which would push anything beside it
  // to the far edge. Without them (a footer from before a reload), hand Claude
  // Code the phrase and let it draw. The waiting-on-agents text is left alone.
  on('ui.render', { component: 'TurnDuration' }, async ($, e, next) => {
    if (e.props.waitingFor) return next(e)

    const phrase = phraseFor(e.requestId, e.props.durationMs)
    const stats = statsFor(e.requestId, e.props.durationMs)
    if (!stats) return next({ ...e, props: { ...e.props, word: phrase } })

    const { Text } = $.ui.resolve(e)
    return <Text dimColor>{footerLine(phrase, e.props.durationMs, stats)}</Text>
  })
}
