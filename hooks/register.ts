import type { Register } from 'claude-code'

// Function hooks, loaded alongside the command hooks in hooks.json. Claude Code
// builds without hooks modules skip this file and keep their default spinner.
export const register: Register = on => {
  // Drop the ellipsis after the spinner word: each nerdflair verb leads with its
  // own icon, so the line reads cleaner bare. A message that ends in its own
  // ellipsis still shows it, since an empty suffix draws the text as given.
  on('ui.render', { component: 'Spinner' }, ($, e, next) =>
    next({ ...e, props: { ...e.props, suffix: '' } }),
  )
}
