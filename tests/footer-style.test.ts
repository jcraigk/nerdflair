import { expect, test } from 'claude-code/testing'

import type { FooterPart } from '../hooks/footer-format'
import { CAP_LEFT, CAP_RIGHT, footerStyleFrom, layoutFooter, type Piece } from '../hooks/footer-style'
import { DEFAULT_FOOTER } from '../hooks/theme'

const C = DEFAULT_FOOTER // tokens #5f8c96, time #91829b, cost #5a7852, track #23262d, beyond #121419
const PARTS: FooterPart[] = [
  { tone: 'tokens', text: 'T 85k' },
  { tone: 'time', text: 'W 8s' },
  { tone: 'cost', text: '$0.38' },
]

// The text a layout draws, fills shown as [grow].
const shown = (pieces: Piece[]) =>
  pieces.map((p) => (p.kind === 'text' ? p.text : p.kind === 'fill' ? `[${p.grow}]` : `{${p.bgs.length}}`)).join('')

test('none draws the parts two spaces apart, without the star or a background', () => {
  const pieces = layoutFooter('none', PARTS, C, 100)
  expect(shown(pieces)).toBe('T 85k  W 8s  $0.38')
  expect(pieces.every((p) => p.kind === 'text' && p.bg === undefined)).toBe(true)
  expect(pieces.filter((p) => p.kind === 'text' && p.text.trim()).map((p) => (p as { color?: string }).color)).toEqual([
    C.tokens,
    C.time,
    C.cost,
  ])
})

test('stripe sets the parts on the track and fills the rest of the row', () => {
  const pieces = layoutFooter('stripe', PARTS, C, 100)
  expect(shown(pieces)).toBe('T 85k  W 8s  $0.38[1]')
  expect(pieces.every((p) => (p.kind === 'text' ? p.bg : p.kind === 'fill' ? p.bg : '') === C.track)).toBe(true)
})

test('bar rounds both ends of a full-width stripe', () => {
  const pieces = layoutFooter('bar', PARTS, C, 100)
  expect(shown(pieces)).toBe(`${CAP_LEFT} T 85k  W 8s  $0.38[1]${CAP_RIGHT}`)
  expect(pieces[0]).toEqual({ kind: 'text', text: CAP_LEFT, color: C.track })
  expect(pieces[pieces.length - 1]).toEqual({ kind: 'text', text: CAP_RIGHT, color: C.track })
})

test('pill rounds a track-colored pill around the parts alone', () => {
  expect(shown(layoutFooter('pill', PARTS, C, 100))).toBe(`${CAP_LEFT} T 85k  W 8s  $0.38 ${CAP_RIGHT}`)
})

test("pills gives each part its own pill, tinted a quarter of the way to the part's color", () => {
  const pieces = layoutFooter('pills', PARTS, C, 100)
  expect(shown(pieces)).toBe(`${CAP_LEFT} T 85k ${CAP_RIGHT} ${CAP_LEFT} W 8s ${CAP_RIGHT} ${CAP_LEFT} $0.38 ${CAP_RIGHT}`)
  // track #23262d toward tokens #5f8c96 by 25%: 50;64;71
  expect(pieces[0]).toEqual({ kind: 'text', text: CAP_LEFT, color: '#324047' })
  expect(pieces[1]).toEqual({ kind: 'text', text: ' T 85k ', color: C.tokens, bg: '#324047' })
})

test("solid fills each pill with the part's color and writes on it in the theme's label color", () => {
  const pieces = layoutFooter('solid', PARTS, C, 100)
  expect(pieces[0]).toEqual({ kind: 'text', text: CAP_LEFT, color: C.tokens })
  expect(pieces[1]).toEqual({ kind: 'text', text: ' T 85k ', color: C.ink, bg: C.tokens })
})

test('fade rounds the left end and fades the track out across the rest of the row', () => {
  const pieces = layoutFooter('fade', PARTS, C, 40)
  const cells = pieces.find((p) => p.kind === 'cells')
  // 40 columns, less the cap, the space and the 18 cells of text
  expect(cells?.kind === 'cells' && cells.bgs.length).toBe(20)
  expect(cells?.kind === 'cells' && cells.bgs[0]).toBe(C.track)
  expect(cells?.kind === 'cells' && cells.bgs[19]).toBe('#020202')
  expect(shown(pieces)).toBe(`${CAP_LEFT} T 85k  W 8s  $0.38{20}`)
})

test('fade on a narrow row leaves the fade out', () => {
  expect(layoutFooter('fade', PARTS, C, 10).some((p) => p.kind === 'cells')).toBe(false)
})

test("split ends the stripe in the beyond color, as the context bar's track does past compaction", () => {
  const pieces = layoutFooter('split', PARTS, C, 100)
  expect(shown(pieces)).toBe(`${CAP_LEFT} T 85k  W 8s  $0.38[7][3]${CAP_RIGHT}`)
  expect(pieces.filter((p) => p.kind === 'fill').map((p) => (p as { bg: string }).bg)).toEqual([C.track, C.beyond])
  expect(pieces[pieces.length - 1]).toEqual({ kind: 'text', text: CAP_RIGHT, color: C.beyond })
})

test('footerStyleFrom reads footer_style, defaulting to pills', () => {
  expect(footerStyleFrom({ footer_style: 'fade' })).toBe('fade')
  expect(footerStyleFrom({ footer_style: 'nope' })).toBe('pills')
  expect(footerStyleFrom({})).toBe('pills')
  expect(footerStyleFrom(undefined)).toBe('pills')
})
