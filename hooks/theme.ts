// The footer's colors, from nerdflair's theme files (assets/themes/<id>.json),
// the same files the status line draws from.

export type FooterColors = { time: string; cost: string; tokens: string }

// The default theme's colors, for when no theme file can be read.
export const DEFAULT_FOOTER: FooterColors = { time: '#91829b', cost: '#5a7852', tokens: '#5f8c96' }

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

// The theme's time, cost and tokens colors, or the default's when any is missing.
export const footerColorsFrom = (theme: unknown): FooterColors => {
  const colors = field(theme, 'colors')
  const time = field(colors, 'time')
  const cost = field(colors, 'cost')
  const tokens = field(colors, 'tokens')
  return typeof time === 'string' && HEX.test(time) && typeof cost === 'string' && HEX.test(cost) && typeof tokens === 'string' && HEX.test(tokens)
    ? { time, cost, tokens }
    : DEFAULT_FOOTER
}
