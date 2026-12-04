import type { On } from 'claude-code'
import { expect, test, type Engine } from 'claude-code/testing'

const FLASK = '\u{F0093}'
const SPINNER = { word: 'Baking', message: null, suffix: '…', mode: 'thinking' } as const

type Drawn = { word: string; suffix: string }

// A hook beneath the plugin records the props the plugin hands down. It has to
// be registered before the test's first call on $.
const recordProps = (on: On) => {
  const seen: Drawn[] = []
  on('ui.render', { component: 'Spinner', plugin: '*' }, (_, e, next) => {
    seen.push({ word: e.props.word, suffix: e.props.suffix })
    return next(e)
  })
  return seen
}

const drawSpinner = ($: Engine, word: string, surface: 'terminal' | 'desktop' | 'vscode' = 'terminal') =>
  $.ui.render({ surface, component: 'Spinner', requestId: 'main', props: { ...SPINNER, word } })

test("a nerdflair verb's icon moves to the end", async ($, on) => {
  const seen = recordProps(on)
  await drawSpinner($, `${FLASK}  Chugging an estus flask`)
  expect(seen).toEqual([{ word: `Chugging an estus flask ${FLASK}`, suffix: '' }])
})

test('a verb led by a plain symbol moves it too', async ($, on) => {
  const seen = recordProps(on)
  await drawSpinner($, '☕  Brewing')
  expect(seen).toEqual([{ word: 'Brewing ☕', suffix: '' }])
})

test("Claude Code's own verbs keep their word and lose the ellipsis", async ($, on) => {
  const seen = recordProps(on)
  await drawSpinner($, 'Baking')
  expect(seen).toEqual([{ word: 'Baking', suffix: '' }])
})

test('every surface gets the same line', async ($, on) => {
  const seen = recordProps(on)
  await drawSpinner($, `${FLASK}  Chugging an estus flask`, 'desktop')
  await drawSpinner($, `${FLASK}  Chugging an estus flask`, 'vscode')
  expect(seen.map(d => d.word)).toEqual([`Chugging an estus flask ${FLASK}`, `Chugging an estus flask ${FLASK}`])
})
