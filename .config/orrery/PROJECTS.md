# Personal project configuration

Edit `projects.local.lisp` (ignored by the home repository). `projects.example.lisp`
shows the declarations. `init.lisp` loads the registry, project commands, and
bindings. In `orrery-user`, `(reload-projects)` replaces the declarations and
atomically refreshes `$XDG_CACHE_HOME/orrery/projects.json` (default `~/.cache`).
If the declarations fail to load, the last successful registry remains in place.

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
| s | Set up the named project contexts declared in `init.lisp` |

Super+e opens Emacs mode. `e` focuses an Emacs frame in the current context
(or cycles through its frames when one already has focus), including frames
attached to this context or presented by its embeds. If there are none,
`visit-emacs-window` opens a new frame using the context's project directory
when available. `n` always opens a new frame. `t` toggles timeblocks.

The registered commands also work through the `orrery` CLI. For example,
`orrery associate-project orrery`, `orrery project-association` and
`orrery visit-project postal`. The REPL equivalents are `(associate-project
"orrery")`, `(clear-project)`, `(current-project-id)`, `(current-project)`,
`(current-project-root)`, `(current-working-directory)`, `(list-projects)`,
`(active-projects)`, `(find-project "orrery")`, `(project-for-path #P"/some/path")`,
and `(export-projects)`. The project readers include `project-id`, `project-name`,
`project-root`, and `project-active`. Path matching is lexical and respects
directory boundaries, including nonexistent roots.

Set `*project-context-setup*` in `init.lisp` to the desired pairs, for example:

```lisp
(setf *project-context-setup*
      '(("Orrery" "orrery") ("Orrery review" "orrery") ("Postal" "postal")
        ("Notes" nil)))
```

Run `(setup-project-contexts)`, `orrery setup-project-contexts`, or Super+a s.
The command is also listed in Super+x. It reuses existing named contexts, creates
missing ones in the declared order, and applies the declared associations.
Use `nil` as the project ID for an ordinary context; it clears any existing
association for that context. The command
keeps the current context; if that context is the trailing blank, it may become
the first new named context, following normal Orrery context creation semantics.
It checks every pair before it changes anything: a duplicate name, an empty
name, an inactive or unknown project, an overlay's name, or an attribute record
that would refuse the project key refuses the whole setup, and nothing changes.
Run it again whenever you like: existing contexts keep their identity and their
other attributes, and only the project is set. It never runs by itself, at load
or while Orrery restores a session.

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
