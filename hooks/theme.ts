// The footer's colors, from nerdflair's theme files (assets/themes/<id>.json),
// the same files the status line draws from.

// The parts' colors, and for the footer's backgrounds: the context bar's
// track and the zone past compaction, the label color written on a filled
// bar, and the terminal-like color a fade ends in.
export type FooterColors = {
  time: string
  cost: string
  tokens: string
  track: string
  beyond: string
  ink: string
  fadeTo: string
}

// The default theme's colors, for when no theme file can be read.
export const DEFAULT_FOOTER: FooterColors = {
  time: '#91829b',
  cost: '#5a7852',
  tokens: '#5f8c96',
  track: '#23262d',
  beyond: '#121419',
  ink: '#121419',
  fadeTo: '#000000',
}

const SAFE_ID = /^[a-z0-9-]+$/
const HEX = /^#[0-9a-fA-F]{6}$/

const field = (json: unknown, key: string): unknown =>
  json !== null && typeof json === 'object' ? (json as Record<string, unknown>)[key] : undefined

const safeId = (id: unknown): id is string => typeof id === 'string' && SAFE_ID.test(id)

// The theme a session draws in: its own (a random pick or theme-session), then
// the setting unless it is random, then the legacy palette, then the default.
// Vibrant, the old default palette, is the default theme now.
export const themeIdFrom = (session: unknown, state: unknown): string => {
  const own = field(session, 'theme')
  const setting = field(state, 'theme')
  const legacy = field(state, 'color')
  const id = safeId(own) ? own
    : safeId(setting) && setting !== 'random' ? setting
    : safeId(legacy) ? legacy
    : 'default'
  return id === 'vibrant' ? 'default' : id
}

const hex = (value: unknown): value is string => typeof value === 'string' && HEX.test(value)

// The theme's footer colors, or the default's when any is missing.
export const footerColorsFrom = (theme: unknown): FooterColors => {
  const colors = field(theme, 'colors')
  const [time, cost, tokens, track, beyond, ink] = ['time', 'cost', 'tokens', 'bar_track', 'bar_beyond', 'pill_text'].map((k) =>
    field(colors, k),
  )
  if (![time, cost, tokens, track, beyond, ink].every(hex)) return DEFAULT_FOOTER
  const fadeTo = field(theme, 'background') === 'light' ? '#ffffff' : '#000000'
  return { time, cost, tokens, track, beyond, ink, fadeTo } as FooterColors
}
