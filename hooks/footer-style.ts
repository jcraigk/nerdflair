import { PART_GAP, type FooterPart } from './footer-format'
import type { FooterColors } from './theme'

// How the footer sits on the row: the styles `/nerdflair footer-style` offers.
export const FOOTER_STYLES = ['none', 'stripe', 'bar', 'pill', 'pills', 'solid', 'fade', 'split'] as const
export type FooterStyle = (typeof FOOTER_STYLES)[number]
export const DEFAULT_STYLE: FooterStyle = 'pills'

// Where the stats sit on the row: the choices `/nerdflair footer-align` offers.
export const FOOTER_ALIGNS = ['left', 'center', 'right'] as const
export type FooterAlign = (typeof FOOTER_ALIGNS)[number]
export const DEFAULT_ALIGN: FooterAlign = 'left'

// The Powerline semicircles the context bar is capped with.
export const CAP_LEFT = ''
export const CAP_RIGHT = ''

// What a layout is made of: text on an optional background, a stretch that
// grows to fill the row (`grow` shares it out; empty without a bg), and a run
// of one-cell backgrounds (the fade).
export type Piece =
  | { kind: 'text'; text: string; color?: string; bg?: string }
  | { kind: 'fill'; bg?: string; grow: number }
  | { kind: 'cells'; bgs: string[] }

// The footer style state.json names, or the default.
export const footerStyleFrom = (state: unknown): FooterStyle => {
  const style = state !== null && typeof state === 'object' ? (state as Record<string, unknown>).footer_style : undefined
  return (FOOTER_STYLES as readonly unknown[]).includes(style) ? (style as FooterStyle) : DEFAULT_STYLE
}

// The alignment state.json names, or the default.
export const footerAlignFrom = (state: unknown): FooterAlign => {
  const align = state !== null && typeof state === 'object' ? (state as Record<string, unknown>).footer_align : undefined
  return (FOOTER_ALIGNS as readonly unknown[]).includes(align) ? (align as FooterAlign) : DEFAULT_ALIGN
}

const rgb = (color: string) => [1, 3, 5].map((i) => parseInt(color.slice(i, i + 2), 16))
const toHex = (channels: number[]) => `#${channels.map((c) => Math.round(c).toString(16).padStart(2, '0')).join('')}`

// The color t of the way from a to b.
const mix = (a: string, b: string, t: number) => {
  const [from, to] = [rgb(a), rgb(b)]
  return toHex(from.map((c, i) => c + (to[i] - c) * t))
}

// Cells a string takes: the footer's icons and text are one cell each.
const cells = (text: string) => [...text].length

const text = (t: string, color?: string, bg?: string): Piece => ({ kind: 'text', text: t, ...(color && { color }), ...(bg && { bg }) })

// The parts two spaces apart, each in its color, on bg when given.
const partsOn = (parts: FooterPart[], colors: FooterColors, bg?: string): Piece[] =>
  parts.map((part, i) => text(`${i > 0 ? PART_GAP : ''}${part.text}`, colors[part.tone], bg))

// One rounded pill per part, colored by fill(part) and written in ink(part).
const pillPerPart = (parts: FooterPart[], fill: (p: FooterPart) => string, ink: (p: FooterPart) => string): Piece[] =>
  parts.flatMap((part, i) => [
    ...(i > 0 ? [text(' ')] : []),
    text(CAP_LEFT, fill(part)),
    text(` ${part.text} `, ink(part), fill(part)),
    text(CAP_RIGHT, fill(part)),
  ])

const fill = (grow: number, bg?: string): Piece => ({ kind: 'fill', grow, ...(bg && { bg }) })

// Stretches that set `middle` on the row as `align` says, in bg (empty without).
const aligned = (align: FooterAlign, middle: Piece[], bg?: string): Piece[] => [
  ...(align === 'left' ? [] : [fill(1, bg)]),
  ...middle,
  ...(align === 'right' ? [] : [fill(1, bg)]),
]

// The footer's pieces for a style and alignment, `columns` wide where the
// style fills the row. Fade starts behind the stats, so it keeps them left.
export const layoutFooter = (
  style: FooterStyle,
  parts: FooterPart[],
  colors: FooterColors,
  columns: number,
  align: FooterAlign = DEFAULT_ALIGN,
): Piece[] => {
  const { track, beyond } = colors
  // The pill styles take the width they need; aligning them puts empty
  // stretches beside them, none at all when left.
  const compact = (pieces: Piece[]) => (align === 'left' ? pieces : aligned(align, pieces))
  const onTrack = partsOn(parts, colors, track)
  const space = (bg: string) => text(' ', undefined, bg)
  switch (style) {
    case 'none':
      return compact(partsOn(parts, colors))
    case 'stripe':
      return aligned(align, onTrack, track)
    case 'bar':
      if (align === 'left') return [text(CAP_LEFT, track), space(track), ...onTrack, fill(1, track), text(CAP_RIGHT, track)]
      return [text(CAP_LEFT, track), space(track), ...aligned(align, onTrack, track), space(track), text(CAP_RIGHT, track)]
    case 'pill':
      return compact([text(CAP_LEFT, track), space(track), ...onTrack, space(track), text(CAP_RIGHT, track)])
    case 'pills':
      return compact(pillPerPart(parts, (p) => mix(track, colors[p.tone], 0.25), (p) => colors[p.tone]))
    case 'solid':
      return compact(pillPerPart(parts, (p) => colors[p.tone], () => colors.ink))
    case 'fade': {
      const head = [text(CAP_LEFT, track), text(' ', undefined, track), ...partsOn(parts, colors, track)]
      const used = 2 + parts.reduce((n, part, i) => n + cells(part.text) + (i > 0 ? PART_GAP.length : 0), 0)
      const n = columns - used
      if (n < 1) return [...head, text(' ', undefined, track), text(CAP_RIGHT, track)]
      return [...head, { kind: 'cells', bgs: Array.from({ length: n }, (_, i) => mix(track, colors.fadeTo, i / n)) }]
    }
    case 'split': {
      // The darker end takes 3 of every 10 spare columns, wherever the stats sit.
      const head = [text(CAP_LEFT, track), space(track)]
      if (align === 'right') return [...head, fill(7, track), fill(3, beyond), ...partsOn(parts, colors, beyond), space(beyond), text(CAP_RIGHT, beyond)]
      const before = align === 'center' ? [fill(5, track)] : []
      const after = align === 'center' ? [fill(2, track), fill(3, beyond)] : [fill(7, track), fill(3, beyond)]
      return [...head, ...before, ...onTrack, ...after, text(CAP_RIGHT, beyond)]
    }
  }
}
