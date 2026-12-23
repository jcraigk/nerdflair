import type { Register } from 'claude-code'

import { footerParts, type TurnStats } from './footer-format'
import { DEFAULT_ALIGN, DEFAULT_STYLE, footerAlignFrom, footerStyleFrom, layoutFooter, type FooterAlign, type FooterStyle } from './footer-style'
import { DEFAULT_FOOTER, footerColorsFrom, themeIdFrom, type FooterColors } from './theme'

// Function hooks, loaded alongside the command hooks in hooks.json. Claude Code
// builds without hooks modules skip this file and keep their default footer.

// A footer and its turn report the same duration; allow for rounding.
const MATCH_MS = 1_500
const KEEP_TURNS = 50

// Undefined where the host keeps no cost or the read fails: the footer then
// leaves the cost out.
const sessionCost = async ($: { session: { usage: () => Promise<{ cost?: { usd: number } }> } }) => {
  try {
    return (await $.session.usage()).cost?.usd
  } catch {
    return undefined
  }
}

const readJson = async ($: { fs: { read: (path: string) => Promise<string> } }, path: string) => {
  try {
    return JSON.parse(await $.fs.read(path)) as unknown
  } catch {
    return undefined
  }
}

// The theme this session's status line draws in, so the footer matches it.
const footerLook = async ($: {
  env: { get: (name: string) => Promise<string | undefined> }
  fs: { read: (path: string) => Promise<string> }
  session: { id: () => Promise<string> }
  plugin: { root: string }
}): Promise<{ colors: FooterColors; style: FooterStyle; align: FooterAlign }> => {
  const fallback = { colors: DEFAULT_FOOTER, style: DEFAULT_STYLE, align: DEFAULT_ALIGN }
  try {
    const home = await $.env.get('HOME')
    if (!home) return fallback
    const dir = `${home}/.claude/nerdflair`
    const sessionId = await $.session.id()
    const session = /^[A-Za-z0-9._-]+$/.test(sessionId) ? await readJson($, `${dir}/sessions/${sessionId}`) : undefined
    const state = await readJson($, `${dir}/state.json`)
    const id = themeIdFrom(session, state)
    return { colors: footerColorsFrom(await readJson($, `${$.plugin.root}/assets/themes/${id}.json`)), style: footerStyleFrom(state), align: footerAlignFrom(state) }
  } catch {
    return fallback
  }
}

// Saves the tool names of the claude.ai connectors the session has now, one per
// line, for the status line's MCP list. Answers what the file now holds, or
// `saved` where nothing was written. No state file means nerdflair is not
// installed, so there is nothing to save for.
const saveConnectors = async (
  $: {
    env: { get: (name: string) => Promise<string | undefined> }
    fs: { read: (path: string) => Promise<string>; write: (path: string, data: string) => Promise<unknown> }
    session: { id: () => Promise<string> }
    tool: { list: () => Promise<readonly { name: string }[]> }
  },
  saved: string | undefined,
) => {
  try {
    const names = (await $.tool.list()).map((t) => t.name).filter((name) => name.startsWith('mcp__claude_ai_'))
    const text = names.map((name) => `${name}\n`).join('')
    if (text === saved) return saved
    const home = await $.env.get('HOME')
    const sessionId = await $.session.id()
    if (!home || !/^[A-Za-z0-9._-]+$/.test(sessionId)) return saved
    const dir = `${home}/.claude/nerdflair`
    if ((await readJson($, `${dir}/state.json`)) === undefined) return saved
    await $.fs.write(`${dir}/sessions/${sessionId}.connectors`, text)
    return text
  } catch {
    return saved
  }
}

export const register: Register = on => {
  // What the connectors file holds, so it is written only on a change.
  let savedConnectors: string | undefined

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
    savedConnectors = await saveConnectors($, savedConnectors)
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
      inputTokens: e.usage
        ? e.usage.input_tokens + e.usage.cache_read_input_tokens + e.usage.cache_creation_input_tokens
        : undefined,
      outputTokens: e.usage?.output_tokens,
      apiMs: apiMs.get(e.turnId) ?? 0,
      ...(await footerLook($)),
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
  // to the far edge. Without them (a footer from before a reload) Claude Code
  // draws its own, as it does the waiting-on-agents text and when the footer
  // style is disabled. The blank line above matches the one Claude Code's
  // footer keeps from the reply.
  on('ui.render', { component: 'TurnDuration' }, async ($, e, next) => {
    const stats = e.props.waitingFor ? undefined : statsFor(e.requestId, e.props.durationMs)
    if (!stats || stats.style === 'disabled') return next(e)

    const { Box, Text } = $.ui.resolve(e)
    const pieces = layoutFooter(stats.style, footerParts(e.props.durationMs, stats), stats.colors, e.viewport?.columns ?? 80, stats.align)
    // One row: text, stretches that grow to share the rest of it, and the fade's cells in
    // a growing box that clips any the measure got wrong.
    return (
      <Box key="footer" marginTop={1} width="100%">
        {pieces.map((piece, i) =>
          piece.kind === 'text' ? (
            <Text key={`p${i}`} color={piece.color} backgroundColor={piece.bg}>
              {piece.text}
            </Text>
          ) : piece.kind === 'fill' ? (
            <Box key={`p${i}`} flexGrow={piece.grow} height={1} {...(piece.bg && { backgroundColor: piece.bg })} />
          ) : (
            <Box key={`p${i}`} flexGrow={1} height={1} overflow="hidden">
              {piece.bgs.map((bg, j) => (
                <Box key={`c${j}`} width={1} height={1} flexShrink={0} backgroundColor={bg} />
              ))}
            </Box>
          ),
        )}
      </Box>
    )
  })
}
