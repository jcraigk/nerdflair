import type { Register } from 'claude-code'

// A nerdflair spinner verb: one icon, two spaces, the phrase (spinners.txt).
const LEADING_ICON = /^(\S)  (.+)$/u

// Function hooks, loaded alongside the command hooks in hooks.json. Claude Code
// builds without hooks modules skip this file and keep their default spinner.
export const register: Register = on => {
  // Move a nerdflair verb's icon to the end of the phrase, where it stands in
  // for the ellipsis, and drop the ellipsis. Claude Code's own verbs have no
  // icon and just lose the ellipsis.
  on('ui.render', { component: 'Spinner' }, ($, e, next) => {
    const icon = LEADING_ICON.exec(e.props.word)
    const word = icon ? `${icon[2]} ${icon[1]}` : e.props.word

    return next({ ...e, props: { ...e.props, word, suffix: '' } })
  })
}
