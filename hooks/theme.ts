// The footer's colors, from nerdflair's theme files (assets/themes/<id>.json),
// the same files the status line draws from.

// The parts' colors, and for the footer's backgrounds: the background it is
// drawn on, the label color written on a filled bar, and the terminal-like
// color a fade ends in.
export type FooterColors = {
  time: string
  cost: string
  tokens: string
  bg: string
  ink: string
  fadeTo: string
}

// Claude Code's own background behind the person's prompt, which the footer
// is drawn on so the two rows match. Plugins cannot name that color, so these
// are Claude Code's values for its dark and light themes.
export const PROMPT_BG = { dark: '#373737', light: '#f0f0f0' }

// The default theme's colors, for when no theme file can be read.
export const DEFAULT_FOOTER: FooterColors = {
  time: '#91829b',
  cost: '#5a7852',
  tokens: '#5f8c96',
  bg: PROMPT_BG.dark,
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
  const [time, cost, tokens, ink] = ['time', 'cost', 'tokens', 'pill_text'].map((k) => field(colors, k))
  if (![time, cost, tokens, ink].every(hex)) return DEFAULT_FOOTER
  const light = field(theme, 'background') === 'light'
  const [bg, fadeTo] = light ? [PROMPT_BG.light, '#ffffff'] : [PROMPT_BG.dark, '#000000']
  return { time, cost, tokens, bg, ink, fadeTo } as FooterColors
}
