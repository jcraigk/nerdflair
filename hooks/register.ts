import type { Register } from 'claude-code'

// nf-md-timer_sand, drawn after the spinner word in place of the ellipsis.
export const SPINNER_SUFFIX = ' \u{F051F}'

const ENDS_IN_ELLIPSIS = /(…|\.\.\.)$/

// Function hooks, loaded alongside the command hooks in hooks.json. Claude Code
// builds without hooks modules skip this file and keep their default spinner.
export const register: Register = on => {
  // Terminal only: the desktop and VS Code draw this row without a Nerd Font.
  // A text that already ends in an ellipsis is left alone, as the engine does.
  on('ui.render', { component: 'Spinner' }, ($, e, next) => {
    const text = e.props.message ?? e.props.word
    if (e.surface !== 'terminal' || ENDS_IN_ELLIPSIS.test(text)) return next(e)

    return next({ ...e, props: { ...e.props, suffix: SPINNER_SUFFIX } })
  })
}
