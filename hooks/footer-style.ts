import { PART_GAP, type FooterPart } from './footer-format'
import type { FooterColors } from './theme'

// How the footer sits on the row: the styles `/nerdflair footer-style` offers.
// disabled draws nothing, leaving the turn to Claude Code's own footer.
export const FOOTER_STYLES = ['default', 'stripe', 'bar', 'pill', 'pills', 'solid', 'fade', 'disabled'] as const
export type FooterStyle = (typeof FOOTER_STYLES)[number]
export type DrawnStyle = Exclude<FooterStyle, 'disabled'>
export const DEFAULT_STYLE: FooterStyle = 'default'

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

// The footer style state.json names, or the default. none, the default
// style's old name, reads as default.
export const footerStyleFrom = (state: unknown): FooterStyle => {
  const saved = state !== null && typeof state === 'object' ? (state as Record<string, unknown>).footer_style : undefined
  const style = saved === 'none' ? 'default' : saved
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
  style: DrawnStyle,
  parts: FooterPart[],
  colors: FooterColors,
  columns: number,
  align: FooterAlign = DEFAULT_ALIGN,
): Piece[] => {
  const { bg } = colors
  // The pill styles take the width they need; aligning them puts empty
  // stretches beside them, none at all when left.
  const compact = (pieces: Piece[]) => (align === 'left' ? pieces : aligned(align, pieces))
  const onBg = partsOn(parts, colors, bg)
  const space = text(' ', undefined, bg)
  switch (style) {
    case 'default':
      return compact(partsOn(parts, colors))
    case 'stripe':
      return aligned(align, onBg, bg)
    case 'bar':
      if (align === 'left') return [text(CAP_LEFT, bg), space, ...onBg, fill(1, bg), text(CAP_RIGHT, bg)]
      return [text(CAP_LEFT, bg), space, ...aligned(align, onBg, bg), space, text(CAP_RIGHT, bg)]
    case 'pill':
      return compact([text(CAP_LEFT, bg), space, ...onBg, space, text(CAP_RIGHT, bg)])
    case 'pills':
      return compact(pillPerPart(parts, (p) => mix(bg, colors[p.tone], 0.25), (p) => colors[p.tone]))
    case 'solid':
      return compact(pillPerPart(parts, (p) => colors[p.tone], () => colors.ink))
    case 'fade': {
      const head = [text(CAP_LEFT, bg), space, ...onBg]
      const used = 2 + parts.reduce((n, part, i) => n + cells(part.text) + (i > 0 ? PART_GAP.length : 0), 0)
      const n = columns - used
      if (n < 1) return [...head, space, text(CAP_RIGHT, bg)]
      return [...head, { kind: 'cells', bgs: Array.from({ length: n }, (_, i) => mix(bg, colors.fadeTo, i / n)) }]
    }
  }
}
