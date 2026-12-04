import type { On } from 'claude-code'
import { expect, test, type Engine } from 'claude-code/testing'

const SPINNER = { word: 'Baking', message: null, suffix: '…', mode: 'thinking' } as const

// A hook beneath the plugin records each suffix the plugin hands down. It has
// to be registered before the test's first call on $.
const recordSuffixes = (on: On) => {
  const seen: string[] = []
  on('ui.render', { component: 'Spinner', plugin: '*' }, (_, e, next) => {
    seen.push(e.props.suffix)
    return next(e)
  })
  return seen
}

const drawSpinner = ($: Engine, surface: 'terminal' | 'desktop' | 'vscode', message: string | null = null) =>
  $.ui.render({ surface, component: 'Spinner', requestId: 'main', props: { ...SPINNER, message } })

test('the spinner word has no trailing ellipsis', async ($, on) => {
  const seen = recordSuffixes(on)
  await drawSpinner($, 'terminal')
  expect(seen).toEqual([''])
})

test('a message override drops it too', async ($, on) => {
  const seen = recordSuffixes(on)
  await drawSpinner($, 'terminal', 'Compacting conversation')
  expect(seen).toEqual([''])
})

test('every surface drops it', async ($, on) => {
  const seen = recordSuffixes(on)
  await drawSpinner($, 'desktop')
  await drawSpinner($, 'vscode')
  expect(seen).toEqual(['', ''])
})
