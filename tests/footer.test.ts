import type { On } from 'claude-code'
import { expect, mock, test, type Engine } from 'claude-code/testing'

import { LONG, MEDIUM, SHORT } from '../hooks/footer-phrases'
import { formatDuration, phraseFor } from '../hooks/footer-format'

const FOOTER = { plugin: 'nerdflair', surface: 'terminal', component: 'TurnDuration' } as const

// A hook beneath the plugin records the word the plugin hands down to Claude
// Code's own footer. It has to be registered before the test's first call on $.
const recordWords = (on: On) => {
  const words: string[] = []
  on('ui.render', { component: 'TurnDuration', plugin: '*' }, (_, e, next) => {
    words.push(e.props.word)
    return next(e)
  })
  return words
}

// Answers $.session.usage() with a running cost the test moves.
const mockCost = (on: On) => {
  const cost = { usd: 0 }
  on('session.usage', () => ({ value: { startedAt: 0, context: { window: 200000 }, rateLimits: [], cost: { usd: cost.usd } } }) as never)
  return cost
}

// Plays one main-loop turn: two API requests of 1.5s each, `outputTokens`
// generated, and the session's cost moving from `before` to `after`.
const playTurn = async (
  $: Engine,
  on: On,
  { turnId, durationMs, outputTokens, before, after }: { turnId: string; durationMs: number; outputTokens: number; before: number; after: number },
  cost: { usd: number },
  clock: { advance: (ms: number) => Promise<void> },
) => {
  cost.usd = before
  await $.turn.start({ text: 'go', turnId } as never)
  for (const index of [0, 1]) {
    for await (const _ of $.turn.step({ turnId, index, model: 'claude-opus-5-5', messageCount: 1 } as never)) {
      // the test's own turn.step hook streams nothing
    }
  }
  cost.usd = after
  await $.turn.complete({
    turnId,
    durationMs,
    answer: 'done',
    isAborted: false,
    reason: 'answer',
    usage: { input_tokens: 10, output_tokens: outputTokens, model: 'claude-opus-5-5' },
  } as never)
}

// Stands in for the engine beneath the plugin: each API request takes 1.5s.
const answerSteps = (on: On, clock: { advance: (ms: number) => Promise<void> }) => {
  on('turn.start', (_, e) => ({ turnId: e.turnId }))
  on('turn.complete', () => ({ text: '' }))
  on('turn.step', async function* (_, e) {
    await clock.advance(1500)
    return { turnId: e.turnId, index: e.index, answer: '', toolUses: [], stopReason: 'end_turn', usage: null } as never
  })
}

test('a short turn gets a short phrase', async ($, on) => {
  const words = recordWords(on)
  await (await $.ui.mount({ ...FOOTER, requestId: 'm1', props: { word: 'Baked', durationMs: 4_000 } })).unmount()
  expect(SHORT).toContain(words[0])
})

test('a medium turn gets a medium phrase', async ($, on) => {
  const words = recordWords(on)
  await (await $.ui.mount({ ...FOOTER, requestId: 'm2', props: { word: 'Baked', durationMs: 90_000 } })).unmount()
  expect(MEDIUM).toContain(words[0])
})

test('a turn of 5 minutes or more gets a long phrase', async ($, on) => {
  const words = recordWords(on)
  await (await $.ui.mount({ ...FOOTER, requestId: 'm3', props: { word: 'Baked', durationMs: 400_000 } })).unmount()
  expect(LONG).toContain(words[0])
})

test('the same footer keeps its phrase when redrawn', async ($, on) => {
  const words = recordWords(on)
  for (const _ of [1, 2, 3]) {
    await (await $.ui.mount({ ...FOOTER, requestId: 'same', props: { word: 'Baked', durationMs: 4_000 } })).unmount()
  }
  expect(new Set(words).size).toBe(1)
})

test("the footer shows the turn's cost, tokens and speed", async ($, on) => {
  const clock = mock.clock(on)
  const cost = mockCost(on)
  answerSteps(on, clock)
  await playTurn($, on, { turnId: 't1', durationMs: 65_000, outputTokens: 4_200, before: 1.1, after: 1.48 }, cost, clock)
  const ui = await $.ui.mount({ ...FOOTER, requestId: 'm4', props: { word: 'Baked', durationMs: 65_000 } })
  // Drawn whole, so the figures follow the text instead of the row's far end.
  // 4,200 tokens over 3s of API time.
  const line = await ui.find({ type: 'Text', text: /^✻ / })
  expect(line?.text).toMatch(/ · \$0\.38 · 4\.2k tokens · 1400 tok\/s$/)
  expect(line?.text.startsWith(`✻ ${phraseFor('m4', 65_000)} for 1m 5s · done `)).toBe(true)
  await ui.unmount()
})

test('a footer with no matching turn shows just the phrase', async ($, on) => {
  const ui = await $.ui.mount({ ...FOOTER, requestId: 'm5', props: { word: 'Baked', durationMs: 65_000 } })
  expect(await ui.find({ type: 'Text', text: /tok\/s/ })).toBeUndefined()
  await ui.unmount()
})

test('a free turn leaves the cost out', async ($, on) => {
  const clock = mock.clock(on)
  const cost = mockCost(on)
  answerSteps(on, clock)
  await playTurn($, on, { turnId: 't2', durationMs: 8_000, outputTokens: 900, before: 2, after: 2 }, cost, clock)
  const ui = await $.ui.mount({ ...FOOTER, requestId: 'm6', props: { word: 'Baked', durationMs: 8_000 } })
  const line = await ui.find({ type: 'Text', text: /^✻ / })
  expect(line?.text).toMatch(/ for 8s · done [^·]+ · 900 tokens · 300 tok\/s$/)
  await ui.unmount()
})

test('a waiting footer is left alone', async ($, on) => {
  const words = recordWords(on)
  await (
    await $.ui.mount({ ...FOOTER, requestId: 'm7', props: { word: 'Baked', durationMs: 4_000, waitingFor: { agents: [], workflows: 1 } } as never })
  ).unmount()
  expect(words).toEqual(['Baked'])
})

test('durations read as Claude Code writes them', () => {
  expect([9_400, 65_000, 3_725_000].map(formatDuration)).toEqual(['9s', '1m 5s', '1h 2m 5s'])
})
