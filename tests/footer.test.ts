import type { On } from 'claude-code'
import { expect, mock, test, type Engine } from 'claude-code/testing'

import { ICONS, formatDuration } from '../hooks/footer-format'
import { DEFAULT_FOOTER, footerColorsFrom, themeIdFrom } from '../hooks/theme'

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

// The footer line as a pattern: {name} for an icon.
const line = (shape: string) =>
  new RegExp(
    '^' +
      shape
        .split(/(\{\w+\})/)
        .map((part) =>
          /^\{\w+\}$/.test(part)
            ? ICONS[part.slice(1, -1) as keyof typeof ICONS]
            : part.replace(/[$.*+?()[\]{}|/\\]/g, '\\$&'),
        )
        .join('') +
      '$',
  )

// Stands in for nerdflair's files: `files` maps a path ending to its text;
// any other read fails, as a missing file does.
const mockFiles = (on: On, files: Record<string, string>) => {
  on('env.get', () => ({ value: '/home/test' }) as never)
  on('session.id', () => ({ value: 's1' }) as never)
  on('fs.read', (_, e) => {
    const path = (e as { path: string }).path
    const hit = Object.keys(files).find((end) => path.endsWith(end))
    if (hit === undefined) throw new Error(`ENOENT: ${path}`)
    return { value: files[hit] } as never
  })
}

// Plays a turn and returns the footer line the plugin draws for it, in the
// plain style unless the test has mocked nerdflair's files itself.
const footerFor = async ($: Engine, on: On, turn: { durationMs: number; outputTokens: number; before: number; after: number }, files = true) => {
  if (files) mockFiles(on, { '/home/test/.claude/nerdflair/state.json': '{"footer_style": "default"}' })
  const clock = mock.clock(on)
  const cost = mockCost(on)
  answerSteps(on, clock)
  await playTurn($, { turnId: 't', ...turn }, cost)
  const ui = await $.ui.mount({ ...FOOTER, requestId: 'm', props: { word: 'Worked', durationMs: turn.durationMs } })
  const found = await ui.find({ key: 'footer' })
  await ui.unmount()
  return found?.text
}

test("the footer shows the turn's cost, tokens in and out, and speed", async ($, on) => {
  // 4,200 tokens over 3s of API time
  expect(await footerFor($, on, { durationMs: 65_000, outputTokens: 4_200, before: 1.1, after: 1.48 })).toMatch(
    line('{coins} 85k{up} 4.2k{down} 1400/s  {watch} 1m 5s  {dollar}0.38'),
  )
})

test('a free turn leaves the cost out', async ($, on) => {
  expect(await footerFor($, on, { durationMs: 8_000, outputTokens: 900, before: 2, after: 2 })).toMatch(
    line('{coins} 85k{up} 900{down} 300/s  {watch} 8s'),
  )
})

test('a short reply leaves the speed out, since first-token wait swamps it', async ($, on) => {
  expect(await footerFor($, on, { durationMs: 6_000, outputTokens: 5, before: 1, after: 1.2 })).toMatch(
    line('{coins} 85k{up} 5{down}  {watch} 6s  {dollar}0.20'),
  )
})

const THEME_T = JSON.stringify({
  name: 'T',
  background: 'light',
  colors: { time: '#111111', cost: '#222222', tokens: '#333333', bar_track: '#444444', pill_text: '#666666' },
})
const T_COLORS = { time: '#111111', cost: '#222222', tokens: '#333333', bg: '#f0f0f0', ink: '#666666', fadeTo: '#ffffff' }

// Plays a turn and returns the set of colors its footer draws in.
const footerColors = async ($: Engine, on: On) => {
  const clock = mock.clock(on)
  const cost = mockCost(on)
  answerSteps(on, clock)
  await playTurn($, { turnId: 't', durationMs: 8_000, outputTokens: 900, before: 1, after: 1.5 }, cost)
  const ui = await $.ui.mount({ ...FOOTER, requestId: 'm', props: { word: 'Worked', durationMs: 8_000 } })
  const colors = JSON.stringify(await ui.drawn()).match(/#[0-9a-f]{6}/g)
  await ui.unmount()
  return new Set(colors)
}

test("the footer takes the session theme's colors", async ($, on) => {
  mockFiles(on, {
    '/home/test/.claude/nerdflair/sessions/s1': '{"chime": "X", "theme": "t"}',
    '/home/test/.claude/nerdflair/state.json': '{"theme": "mono", "footer_style": "default"}',
    '/assets/themes/t.json': THEME_T,
  })
  expect(await footerColors($, on)).toEqual(new Set(['#111111', '#222222', '#333333']))
})

test("without a session theme, the footer takes the state's theme", async ($, on) => {
  mockFiles(on, {
    '/home/test/.claude/nerdflair/state.json': '{"theme": "t", "footer_style": "default"}',
    '/assets/themes/t.json': THEME_T,
  })
  expect(await footerColors($, on)).toEqual(new Set(['#111111', '#222222', '#333333']))
})

test("an unreadable theme falls back to the default theme's colors", async ($, on) => {
  mockFiles(on, { '/home/test/.claude/nerdflair/state.json': '{"theme": "t", "footer_style": "default"}' })
  expect(await footerColors($, on)).toEqual(new Set(['#91829b', '#5a7852', '#5f8c96']))
})

test('themeIdFrom prefers the session, skips random, and rejects unsafe ids', () => {
  expect(themeIdFrom({ theme: 'nord' }, { theme: 'mono' })).toBe('nord')
  expect(themeIdFrom({ theme: '../x' }, { theme: 'mono' })).toBe('mono')
  expect(themeIdFrom(undefined, { theme: 'random', color: 'muted' })).toBe('muted')
  expect(themeIdFrom(undefined, { color: 'default' })).toBe('default')
  expect(themeIdFrom('junk', null)).toBe('default')
  expect(themeIdFrom(undefined, { color: 'vibrant' })).toBe('default')
  expect(themeIdFrom(undefined, { theme: 'vibrant' })).toBe('default')
})

test('footerColorsFrom checks every color', () => {
  expect(footerColorsFrom(JSON.parse(THEME_T))).toEqual(T_COLORS)
  expect(footerColorsFrom({ colors: { ...JSON.parse(THEME_T).colors, pill_text: undefined } })).toEqual(DEFAULT_FOOTER)
  expect(footerColorsFrom({ colors: { time: '#111111', cost: 'red', tokens: '#333333' } })).toEqual(DEFAULT_FOOTER)
})

test("a footer with no matching turn is Claude Code's own", async ($, on) => {
  const words = recordHandedDown(on)
  const ui = await $.ui.mount({ ...FOOTER, requestId: 'm5', props: { word: 'Worked', durationMs: 65_000 } })
  expect(await ui.find({ key: 'footer' })).toBeUndefined()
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

// Sets up once, then each call plays a turn with footer_style set and returns
// the mounted footer's tree and text.
const styleDrawer = (on: On) => {
  const files: Record<string, string> = {}
  mockFiles(on, files)
  const clock = mock.clock(on)
  const cost = mockCost(on)
  answerSteps(on, clock)
  let n = 0
  return async ($: Engine, style: string, columns = 60, align?: string) => {
    files['/home/test/.claude/nerdflair/state.json'] = JSON.stringify({ footer_style: style, footer_align: align })
    n += 1
    await playTurn($, { turnId: `t${n}`, durationMs: 8_000, outputTokens: 900, before: 1, after: 1.5 }, cost)
    const ui = await $.ui.mount({ ...FOOTER, requestId: `m${n}`, props: { word: 'Worked', durationMs: 8_000 }, viewport: { columns, rows: 30 } } as never)
    const tree = JSON.stringify(await ui.drawn())
    const text = (await ui.find({ key: 'footer' }))?.text
    await ui.unmount()
    return { tree, text }
  }
}

test('the footer draws without the star in every style', async ($, on) => {
  const draw = styleDrawer(on)
  for (const style of ['default', 'fade']) {
    const { text } = await draw($, style)
    expect(text).toContain('85k')
    expect(text).not.toContain('✻')
  }
})

test('by default the stats sit at the left with no background', async ($, on) => {
  const { tree, text } = await styleDrawer(on)($, 'unset-style')
  expect(text).toMatch(new RegExp(`^${ICONS.coins} 85k`))
  expect(tree).not.toContain('"backgroundColor"')
  expect(tree).not.toMatch(/"flexGrow":1\b/)
})

test("disabled leaves the turn to Claude Code's own footer", async ($, on) => {
  const words = recordHandedDown(on)
  const { text } = await styleDrawer(on)($, 'disabled')
  expect(text).toBeUndefined()
  expect(words).toEqual(['Worked'])
})

test('a full-width style fills the rest of the row with the prompt row\'s background', async ($, on) => {
  const { tree } = await styleDrawer(on)($, 'stripe')
  expect(tree).toMatch(/"flexGrow":1[^}]*"backgroundColor":"#373737"|"backgroundColor":"#373737"[^}]*"flexGrow":1/)
})

test('fade draws one cell per remaining column, measured from the viewport', async ($, on) => {
  const draw = styleDrawer(on)
  const narrow = (await draw($, 'fade', 40)).tree.match(/"width":1\b/g)?.length ?? 0
  const wide = (await draw($, 'fade', 60)).tree.match(/"width":1\b/g)?.length ?? 0
  expect(wide - narrow).toBe(20)
})

test('the alignment setting can set the stats left, with a single stretch after them', async ($, on) => {
  const { tree } = await styleDrawer(on)($, 'stripe', 60, 'left')
  expect(tree.match(/"flexGrow":1\b/g)?.length).toBe(1)
})

test("the footer is drawn on Claude Code's prompt background: dark for dark themes, light for light", () => {
  const dark = { ...JSON.parse(THEME_T), background: 'dark' }
  expect(footerColorsFrom(dark).bg).toBe('#373737')
  expect(footerColorsFrom(JSON.parse(THEME_T)).bg).toBe('#f0f0f0')
})
