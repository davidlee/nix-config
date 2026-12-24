# Personal project configuration

Orrery ships projects: the registry, the commands and the Super+a mode. See
`docs/projects.md` in its repository. This config adds to them and needs a core that
ships them (orrery SL-053, `main`/`stable` at 5658ef59 or later).

| File | Holds |
| --- | --- |
| `~/.config/projects/projects.lisp` | the project declarations, private and in no repository. Super+a Shift+p edits them, Super+a r reloads them |
| `project-settings.lisp` | editor, file manager, terminal, file actions, and the one-list project picker |
| `integrations.lisp` | pickers, Emacs and zmx |
| `bindings.lisp` | what is added to orrery's project mode: `p` and `z` |

Super+a p is a prototype (orrery IMP-239): one list of each project's contexts, then
the projects that have none.

## Emacs mode

Super+e opens Emacs mode. `e` focuses an Emacs frame in the current context
(or cycles through its frames when one already has focus), including frames
attached to this context or presented by its embeds. If there are none,
`visit-emacs-window` opens a new frame using the context's project directory
when available. `n` always opens a new frame. `t` toggles timeblocks.

`d` opens or focuses the project's Dired frame. A frame keeps its Dired role
while its active tab displays Dired at or below the launch directory. Once
that tab stops showing a matching Dired buffer, Emacs clears the `emacs` role
using the frame's `emacs-frame` attribute. The next `d` opens a new frame.

`g` starts a fresh Consult ripgrep search at the current project's root in a
new frame. Selecting a match keeps the frame for editing. Cancelling closes
that search frame.
