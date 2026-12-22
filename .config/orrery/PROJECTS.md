# Personal project configuration

Edit `projects.local.lisp` (ignored by the home repository). `projects.example.lisp`
shows the declarations. `init.lisp` loads the registry, project commands, and
bindings. In `orrery-user`, `(reload-projects)` replaces the declarations and
atomically refreshes `$XDG_CACHE_HOME/orrery/projects.json` (default `~/.cache`).
If the declarations fail to load, the last successful registry remains in place.

Super+a opens application mode. The next key can be pressed with Super held.

| Key | Action |
| --- | --- |
| e | Open Emacs in the current project's directory, visiting it in Dired |
| t | Open Ghostty in the current project's directory (also Super+Return from root) |
| a | Associate the current context with an active project |
| c | Clear the context's association |
| i | Inspect the current context's project via a notification |
| p | Visit a project, choose an associated context, or name a new one |

The registered commands also work through the `orrery` CLI. For example,
`orrery associate-project orrery`, `orrery project-association` and
`orrery visit-project postal`. The REPL equivalents are `(associate-project
"orrery")`, `(clear-project)`, `(current-project-id)`, `(current-project)`,
`(current-project-root)`, `(current-working-directory)`, `(list-projects)`,
`(active-projects)`, `(find-project "orrery")`, `(project-for-path #P"/some/path")`,
and `(export-projects)`. The project readers include `project-id`, `project-name`,
`project-root`, and `project-active`. Path matching is lexical and respects
directory boundaries, including nonexistent roots.

Associations belong to a live context object. They survive registry and config
reloads, context renames and reordering. An unnamed empty context can be collected
when you leave it, and restarting Orrery loses associations. The registry and
export are independent of that lifetime. A missing or inactive declaration can
be inspected by ID; inactive projects already associated remain usable.
Launchers fall back to their existing default behaviour for missing roots.

`project-registry-test.lisp` exercises declarations, nested and sibling paths,
replacement, duplicate IDs, missing files, and JSON in an isolated registry.
Load it in a fresh image with the Orrery system and the `orrery-user` package.
