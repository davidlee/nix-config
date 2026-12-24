# Personal project configuration

`init.lisp` works on two cores. It asks whether the running one ships the project
mode (`shipped-project-mode-p`) and loads whole files to suit:

| File | Shipped mode | No shipped mode |
| --- | --- | --- |
| `integrations.lisp`: pickers, Emacs, zmx | yes | yes |
| `project-settings.lisp`: editor, file manager, terminal, file actions | yes | |
| `projects.lisp`, `project-registry.lisp`: the prototype | | yes |
| `project-mode.lisp`: the prototype's keys (from `bindings.lisp`) | | yes |
| Project declarations | `~/.config/projects/projects.lisp` | `projects.local.lisp` |

`projects.local.lisp` serves only a core without the mode, until the prototype is
retired. Until then, make a change to the declarations in both files. For the shipped
commands, see `docs/projects.md` in the orrery repository. Changing core needs a
restart: don't reload this config across the change.

The rest of this file describes the prototype, except Super+e, which works on both.

## The prototype

Edit `projects.local.lisp` (ignored by the home repository). `projects.example.lisp`
shows the declarations. In `orrery-user`, `(reload-projects)` replaces the declarations and
atomically refreshes `$XDG_CACHE_HOME/orrery/projects.json` (default `~/.cache`).
If the declarations fail to load, the last successful registry remains in place.
Reload them from project mode with Super+a r, or run `orrery reload-project-registry`.
The command reports the number of active projects.

Super+a opens project mode. The next key can be pressed with Super held.

| Key | Action |
| --- | --- |
| e | Open Emacs in the current project's directory, visiting it in Dired |
| t | Open Ghostty in the current project's directory (also Super+Return from root) |
| f | Open Strata in the current project's directory |
| a | Associate the current context with an active project |
| c | Clear the context's association |
| i | Inspect the current context's project via a notification |
| p | Visit a project, choose an associated context, or name a new one |
| Shift+p | Edit the project declarations |
| r | Reload project declarations |
| s | Pick a project and switch to its named context, creating and associating it as needed |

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

The registered commands also work through the `orrery` CLI. For example,
`orrery associate-project orrery`, `orrery project-association` and
`orrery visit-project postal`. The REPL equivalents are `(associate-project
"orrery")`, `(clear-project)`, `(current-project-id)`, `(current-project)`,
`(current-project-root)`, `(current-working-directory)`, `(list-projects)`,
`(active-projects)`, `(find-project "orrery")`, `(project-for-path #P"/some/path")`,
and `(export-projects)`. The project readers include `project-id`, `project-name`,
`project-root`, and `project-active`. Path matching is lexical and respects
directory boundaries, including nonexistent roots.

Super+a s opens the active project picker. Choose a project to create or reuse
an ordinary context with the project's display name, set its project association,
and switch to it. Other context attributes are preserved. The command checks the
name and association before creating a context, and refuses an overlay name or
an invalid attribute record. It is also available as `orrery setup-project-context`
(with an optional project ID), or `(setup-project-context)` in the REPL.

An association is the context attribute `project`, a string project ID; this
config is the only reader of that key and leaves every other attribute alone.
`associate-project` sets it, `clear-project` deletes it, and both act on the
current context. Attributes belong to the context, so an association survives registry and config reloads, context
renames and reordering, and an ordinary Orrery restart under the same river,
which restores the context with its ID and attributes. An associated context is
never collected automatically, even unnamed and empty; `close-context` removes
it and its association. The registry and export are independent of that
lifetime. A missing or inactive declaration can be inspected by ID; inactive
projects already associated remain usable. Launchers fall back to their
existing default behaviour when the context has no project, a value that is not
a string, an unknown ID, or a root that does not exist.

The attribute store needs an Orrery core with context attributes (orrery SL-048,
`main`/`stable` at e80e6ac2 or later). Deploy that core first, then this config.
Associations made under the earlier config lived in a weak table of live
contexts and are not carried over: after the first restart onto this config,
re-associate once, by hand (`Super+a a`) or with the setup command (`Super+a s`).

`project-registry-test.lisp` exercises declarations, nested and sibling paths,
replacement, duplicate IDs, missing files, and JSON in an isolated registry.
Load it in a fresh image with the Orrery system and the `orrery-user` package.
