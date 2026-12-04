import type { On } from 'claude-code'
import { expect, mock, test, type Engine } from 'claude-code/testing'

import { formatClock, formatDuration } from '../hooks/footer-format'

const FOOTER = { plugin: 'nerdflair', surface: 'terminal', component: 'TurnDuration' } as const

// A hook beneath the plugin records each footer handed down to Claude Code's
// own drawing. It has to be registered before the test's first call on $.
const recordHandedDown = (on: On) => {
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
  { turnId, durationMs, outputTokens, before, after }: { turnId: string; durationMs: number; outputTokens: number; before: number; after: number },
  cost: { usd: number },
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
    usage: {
      input_tokens: 40_000,
      cache_read_input_tokens: 30_000,
      cache_creation_input_tokens: 15_000,
      output_tokens: outputTokens,
      model: 'claude-opus-5-5',
    },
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

// Plays a turn and returns the footer line the plugin draws for it.
const footerFor = async ($: Engine, on: On, turn: { durationMs: number; outputTokens: number; before: number; after: number }) => {
  const clock = mock.clock(on)
  const cost = mockCost(on)
  answerSteps(on, clock)
  await playTurn($, { turnId: 't', ...turn }, cost)
  const ui = await $.ui.mount({ ...FOOTER, requestId: 'm', props: { word: 'Worked', durationMs: turn.durationMs } })
  const line = await ui.find({ type: 'Text', text: /^✻ / })
  await ui.unmount()
  return line?.text
}

test("the footer shows the turn's cost, tokens in and out, and speed", async ($, on) => {
  // 4,200 tokens over 3s of API time
  expect(await footerFor($, on, { durationMs: 65_000, outputTokens: 4_200, before: 1.1, after: 1.48 })).toMatch(
    /^✻ Worked for 1m 5s til \d{1,2}:\d{2}[ap]m · \$0\.38 · 85k in · 4\.2k out · 1400 tok\/s$/,
  )
})

test('a free turn leaves the cost out', async ($, on) => {
  expect(await footerFor($, on, { durationMs: 8_000, outputTokens: 900, before: 2, after: 2 })).toMatch(
    /^✻ Worked for 8s til \d{1,2}:\d{2}[ap]m · 85k in · 900 out · 300 tok\/s$/,
  )
})

test('a short reply leaves the speed out, since first-token wait swamps it', async ($, on) => {
  expect(await footerFor($, on, { durationMs: 6_000, outputTokens: 5, before: 1, after: 1.2 })).toMatch(
    /^✻ Worked for 6s til \d{1,2}:\d{2}[ap]m · \$0\.20 · 85k in · 5 out$/,
  )
})

test("a footer with no matching turn is Claude Code's own", async ($, on) => {
  const words = recordHandedDown(on)
  const ui = await $.ui.mount({ ...FOOTER, requestId: 'm5', props: { word: 'Worked', durationMs: 65_000 } })
  expect(await ui.find({ type: 'Text', text: /^✻ / })).toBeUndefined()
  await ui.unmount()
  expect(words).toEqual(['Worked'])
})

test('a waiting footer is left alone', async ($, on) => {
  const words = recordHandedDown(on)
  await (
    await $.ui.mount({ ...FOOTER, requestId: 'm7', props: { word: 'Worked', durationMs: 4_000, waitingFor: { agents: [], workflows: 1 } } as never })
  ).unmount()
  expect(words).toEqual(['Worked'])
})

test('durations read as Claude Code writes them', () => {
  expect([9_400, 65_000, 3_725_000].map(formatDuration)).toEqual(['9s', '1m 5s', '1h 2m 5s'])
})

test('the time reads like 12:03am, in local time', () => {
  const at = (h: number, m: number) => new Date(2026, 11, 4, h, m).getTime()
  expect([at(0, 3), at(11, 46), at(12, 0), at(13, 5), at(23, 59)].map(formatClock)).toEqual([
    '12:03am',
    '11:46am',
    '12:00pm',
    '1:05pm',
    '11:59pm',
  ])
})
