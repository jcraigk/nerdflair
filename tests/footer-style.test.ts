import { expect, test } from 'claude-code/testing'

import type { FooterPart } from '../hooks/footer-format'
import { CAP_LEFT, CAP_RIGHT, footerAlignFrom, footerStyleFrom, layoutFooter, type Piece } from '../hooks/footer-style'
import { DEFAULT_FOOTER } from '../hooks/theme'

const C = DEFAULT_FOOTER // tokens #5f8c96, time #91829b, cost #5a7852, bg #373737 (the prompt row)
const PARTS: FooterPart[] = [
  { tone: 'tokens', text: 'T 85k' },
  { tone: 'time', text: 'W 8s' },
  { tone: 'cost', text: '$0.38' },
]

// The text a layout draws, fills shown as [grow].
const shown = (pieces: Piece[]) =>
  pieces.map((p) => (p.kind === 'text' ? p.text : p.kind === 'fill' ? `[${p.grow}]` : `{${p.bgs.length}}`)).join('')

test('default draws the parts two spaces apart, without the star or a background', () => {
  const pieces = layoutFooter('default', PARTS, C, 100, 'left')
  expect(shown(pieces)).toBe('T 85k  W 8s  $0.38')
  expect(pieces.every((p) => p.kind === 'text' && p.bg === undefined)).toBe(true)
  expect(pieces.filter((p) => p.kind === 'text' && p.text.trim()).map((p) => (p as { color?: string }).color)).toEqual([
    C.tokens,
    C.time,
    C.cost,
  ])
})

test('stripe sets the parts on the background and fills the rest of the row', () => {
  const pieces = layoutFooter('stripe', PARTS, C, 100, 'left')
  expect(shown(pieces)).toBe('T 85k  W 8s  $0.38[1]')
  expect(pieces.every((p) => (p.kind === 'text' ? p.bg : p.kind === 'fill' ? p.bg : '') === C.bg)).toBe(true)
})

test('bar rounds both ends of a full-width stripe', () => {
  const pieces = layoutFooter('bar', PARTS, C, 100, 'left')
  expect(shown(pieces)).toBe(`${CAP_LEFT} T 85k  W 8s  $0.38[1]${CAP_RIGHT}`)
  expect(pieces[0]).toEqual({ kind: 'text', text: CAP_LEFT, color: C.bg })
  expect(pieces[pieces.length - 1]).toEqual({ kind: 'text', text: CAP_RIGHT, color: C.bg })
})

test('pill rounds a background-colored pill around the parts alone', () => {
  expect(shown(layoutFooter('pill', PARTS, C, 100, 'left'))).toBe(`${CAP_LEFT} T 85k  W 8s  $0.38 ${CAP_RIGHT}`)
})

test("pills gives each part its own pill, tinted a quarter of the way to the part's color", () => {
  const pieces = layoutFooter('pills', PARTS, C, 100, 'left')
  expect(shown(pieces)).toBe(`${CAP_LEFT} T 85k ${CAP_RIGHT} ${CAP_LEFT} W 8s ${CAP_RIGHT} ${CAP_LEFT} $0.38 ${CAP_RIGHT}`)
  // bg #373737 (the prompt row) toward tokens #5f8c96 by 25%: 50;64;71
  expect(pieces[0]).toEqual({ kind: 'text', text: CAP_LEFT, color: '#414c4f' })
  expect(pieces[1]).toEqual({ kind: 'text', text: ' T 85k ', color: C.tokens, bg: '#414c4f' })
})

test("solid fills each pill with the part's color and writes on it in the theme's label color", () => {
  const pieces = layoutFooter('solid', PARTS, C, 100, 'left')
  expect(pieces[0]).toEqual({ kind: 'text', text: CAP_LEFT, color: C.tokens })
  expect(pieces[1]).toEqual({ kind: 'text', text: ' T 85k ', color: C.ink, bg: C.tokens })
})

test('fade rounds the left end and fades the background out across the rest of the row', () => {
  const pieces = layoutFooter('fade', PARTS, C, 40)
  const cells = pieces.find((p) => p.kind === 'cells')
  // 40 columns, less the cap, the space and the 18 cells of text
  expect(cells?.kind === 'cells' && cells.bgs.length).toBe(20)
  expect(cells?.kind === 'cells' && cells.bgs[0]).toBe(C.bg)
  expect(cells?.kind === 'cells' && cells.bgs[19]).toBe('#030303')
  expect(shown(pieces)).toBe(`${CAP_LEFT} T 85k  W 8s  $0.38{20}`)
})

test('fade on a narrow row leaves the fade out', () => {
  expect(layoutFooter('fade', PARTS, C, 10).some((p) => p.kind === 'cells')).toBe(false)
})

test('footerStyleFrom reads footer_style, defaulting to default', () => {
  expect(footerStyleFrom({ footer_style: 'fade' })).toBe('fade')
  expect(footerStyleFrom({ footer_style: 'nope' })).toBe('default')
  // split was dropped before release; a saved one falls back
  expect(footerStyleFrom({ footer_style: 'split' })).toBe('default')
  expect(footerStyleFrom({})).toBe('default')
  expect(footerStyleFrom(undefined)).toBe('default')
})

test('footerStyleFrom reads disabled', () => {
  expect(footerStyleFrom({ footer_style: 'disabled' })).toBe('disabled')
})

test('a saved none, the default style\'s old name, reads as default', () => {
  expect(footerStyleFrom({ footer_style: 'none' })).toBe('default')
})

const fills = (pieces: Piece[]) => pieces.filter((p) => p.kind === 'fill').map((p) => (p as { bg?: string }).bg)

test('center sets a pill style between two empty stretches that share the rest of the row', () => {
  const pieces = layoutFooter('pill', PARTS, C, 100, 'center')
  expect(shown(pieces)).toBe(`[1]${CAP_LEFT} T 85k  W 8s  $0.38 ${CAP_RIGHT}[1]`)
  expect(fills(pieces)).toEqual([undefined, undefined])
})

test('right pushes the pills to the end of the row', () => {
  const pieces = layoutFooter('pills', PARTS, C, 100, 'right')
  expect(shown(pieces).startsWith(`[1]${CAP_LEFT} T 85k `)).toBe(true)
  expect(pieces[pieces.length - 1]).toMatchObject({ kind: 'text', text: CAP_RIGHT })
})

test('center and right move the stats within a stripe, the stretches in the background', () => {
  expect(shown(layoutFooter('stripe', PARTS, C, 100, 'center'))).toBe('[1]T 85k  W 8s  $0.38[1]')
  const right = layoutFooter('stripe', PARTS, C, 100, 'right')
  expect(shown(right)).toBe('[1]T 85k  W 8s  $0.38')
  expect(fills(right)).toEqual([C.bg])
})

test('center and right move the stats within the bar, a space inside each cap', () => {
  expect(shown(layoutFooter('bar', PARTS, C, 100, 'center'))).toBe(`${CAP_LEFT} [1]T 85k  W 8s  $0.38[1] ${CAP_RIGHT}`)
  expect(shown(layoutFooter('bar', PARTS, C, 100, 'right'))).toBe(`${CAP_LEFT} [1]T 85k  W 8s  $0.38 ${CAP_RIGHT}`)
})

test('fade keeps the stats at the left, where its fade starts', () => {
  expect(layoutFooter('fade', PARTS, C, 40, 'center')).toEqual(layoutFooter('fade', PARTS, C, 40))
})

test('footerAlignFrom reads footer_align, defaulting to left', () => {
  expect(footerAlignFrom({ footer_align: 'center' })).toBe('center')
  expect(footerAlignFrom({ footer_align: 'left' })).toBe('left')
  expect(footerAlignFrom({ footer_align: 'middle' })).toBe('left')
  expect(footerAlignFrom(undefined)).toBe('left')
})
