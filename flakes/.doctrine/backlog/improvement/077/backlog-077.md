# IMP-077: River as a systemd graphical session, with orrery as its WM

<!-- Backlog item body — context, detail, links. The structured, queried fields
     live in the sister `backlog-NNN.toml`; this prose is free-form and is never
     structurally parsed (the storage rule). -->

## Why

The River greeter session (`features/compositor.nix`, `compositor.river`)
runs `river`, which runs `~/.config/river/init`, which runs `exec argen`. That
session has never been booted as the main desktop. As that init file says, it
is not wired into systemd's graphical session (desktop.core binds its units
to `graphical-session.target`) and lacks umbriel's autostart (noctalia,
vicinae server, 1password, signal).

orrery (`~/dev/orrery`, a Common Lisp WM for river) is to become this
session's window manager: `orrery:IMP-005`, `orrery:REQ-003`, `orrery:QUE-001`.
It needs supervision: if orrery exits, river keeps running with no WM and no
key works, so something must start a new orrery, which takes over the
windows.

## Evidence (headless river 0.5.2, 2026-12-06)

- Killed after it connects, orrery leaves river running. River logs only
  `debug(wm): active river_window_manager_v1 destroyed`.
- A second orrery started against the same river takes over.
- When river exits, it sends SIGTERM to its init process.
- When river ends, orrery exits by itself (its display is gone).

## Sketch (to agree before implementation)

Modelled on umbriel's units (`umbriel-session.target`: BindsTo/Wants
`graphical-session.target`, After `graphical-session-pre.target`). One
difference: river is launched by the greeter, not by systemd, so river's init
script owns the target's lifetime.

```
greeter ─► river ─► ~/.config/river/init
                      ├─ systemctl --user import-environment WAYLAND_DISPLAY XDG_CURRENT_DESKTOP
                      ├─ systemctl --user start river-session.target
                      └─ trap TERM → systemctl --user stop river-session.target; sleep until signalled
river-session.target   BindsTo + Wants graphical-session.target; After graphical-session-pre.target
orrery.service         PartOf + WantedBy river-session.target
                       ExecStart = %h/dev/orrery/.worktrees/stable/scripts/session   (orrery's SBCL and env)
                       Restart=always, RestartSec=1; [Unit] StartLimitIntervalSec=0
autostart units        as under umbriel, via graphical-session.target
```

- `Restart=always`, not `on-failure`: `(orrery:stop)` exits 0 and is meant
  to restart orrery in a fresh image.
- `StartLimitIntervalSec=0`: giving up leaves a session with no working keys.
- `ExecStart` runs `scripts/session`, not `sbcl --script`: `--script`
  implies `--lose-on-corruption`, so a stack overflow kills orrery before its
  session debugger hook sees it (orrery `774737e`).
- Where orrery's SBCL comes from (open): proposed, orrery's flake exports its
  SBCL with orrery's Lisp libraries as a package, and this flake takes orrery
  as an input for that package only. The unit runs the `stable` worktree
  (`~/dev/orrery/.worktrees/stable`), not a store copy. The `stable` branch
  moves forward only to commits that passed tests, and development never edits
  that worktree. So each restart runs the latest stable code.
- Session identity: river's `XDG_CURRENT_DESKTOP`. This touches ISS-001
  (identity hard-coded to niri); settle the two together.
- argen stays available as the fallback WM.

## Before this

A first real boot of the River session with orrery under a plain shell loop
in `~/.config/river/init` (the loop is in orrery's README, on its unmerged
`session-wm` branch), to see what the bare session lacks. That boot also
serves as orrery's live check. Its findings feed this item.

### Status (2026-12-06): init ready, boot not yet done

`~/.config/river/init` now runs orrery under that loop:

- orrery from `~/dev/orrery/.worktrees/session-wm` until that branch merges
  (since repointed to `stable`; see below).
- Tools: `nix build <orrery>#dev-tools` (out-link
  `~/.local/state/orrery/tools`, a GC root) on `PATH`, plus the env its flake
  declares (`dev-tools.passthru.devEnv.env`, via `nix eval --apply`), minus
  `FONTCONFIG_FILE`. That file lists only Hasklug, for jails. Every client
  orrery spawns would inherit it. The host has Hasklug.
- Falls back to `exec argen` if the build or the evaluation fails.
- Log: `~/.local/state/orrery/session.log`, one `== orrery start/exit` line
  per restart.

Checked under headless river 0.5.2: the tools build in about 2 s, orrery
connects (`orrery: managing wayland-N`), and when river ends, no orrery is
left. If the nested live check still holds slynk's port 4008, the init file
reports `EADDRINUSE` and orrery runs on.

Watch for in the boot (inference, untested):
- `LD_LIBRARY_PATH` (orrery's wayland, xkbcommon, cairo) leaks into every
  client orrery spawns. It takes precedence over their RUNPATH.
- Whether `nix` and the user's env (e.g. `SSH_AUTH_SOCK`) reach the greeter's
  session.
- What is missing without `graphical-session.target`: the bar, launcher,
  portals, 1Password, notifications.

### First boot (2026-12-06): orrery is the primary WM; session target added

Observed (journal, user manager): `emacs.service` failed with
`Dependency failed` after `Current graphical user session is inactive.` That
line is systemd's message for an unmet `Requisite=graphical-session.target`
(the target's Description plus "is inactive"), not the greeter's. logind marks
the greetd session (`Type=wayland`, `Active=yes`) correctly.

Built (the first half of the sketch, without orrery.service):
- `river-session.target` (Home Manager, `features/compositor.nix`):
  `BindsTo`/`Wants` `graphical-session.target`, `Wants`/`Before`
  `xdg-desktop-autostart.target`, `After` `graphical-session-pre.target`;
  the same as `umbriel-session.target`.
- `~/.config/river/init` unsets, then publishes (`dbus-update-activation-environment
  --systemd`) the names umbriel publishes: `WAYLAND_DISPLAY DISPLAY
  XDG_CURRENT_DESKTOP XDG_SESSION_DESKTOP XDG_SESSION_TYPE XCURSOR_THEME
  XCURSOR_SIZE`, also unsetting `UMBRIEL_SOCKET`. It then starts the target.
  An `EXIT` trap stops it; `TERM`/`HUP`/`INT` exit.
- The loop runs `while kill -0 "$PPID"` (river). Found by the user: a river
  that crashes sends no SIGTERM, and `while true` restarted orrery against a
  dead display. river 0.5.2 sets no parent-death signal (`main.zig`: it sends
  SIGTERM to the init's process group only when it shuts down cleanly).
- The argen fallback is `argen; exit`, not `exec argen`. `exec` would drop
  the trap.
- The init stops `river-session.target` before it publishes the environment.
  Observed at the first restart: the old session's init had no trap, so the
  target stayed active. walker and goad restarted against the dead
  `WAYLAND_DISPLAY` and failed (walker hit its start limit). The new init's
  start was then a no-op, so the autostart units (blueman, flameshot) did not
  come back. Recovered by hand with `reset-failed` and a start.

Verified live (2026-12-06, the second boot): `river-session.target`,
`graphical-session.target` and `emacs.service` are active, `WAYLAND_DISPLAY`
is river's, and the user manager has no failed units.

Repointed (2026-12-06): the init runs `~/dev/orrery/.worktrees/stable`
(`ba0f3e4`, the IMP-005 merge; its `flake.nix` is the same as session-wm's).
The init was replaced by a new file, not edited in place: the running shell
still reads its old file. The path is read once per river session, so the
change takes effect at the next river login. After that, each orrery restart
(`(orrery:stop)`) runs stable's current code. The tools and env
(`<orrery>#dev-tools`) are also built once per river session, so a change to
stable's flake needs a river restart.

Checked: headless river, `systemctl` and `dbus-update-activation-environment`
stubbed, river SIGKILLed after orrery connected. orrery exits 1, the loop
ends, the trap calls `systemctl --user stop --no-block river-session.target`,
and no init is left. shellcheck clean.

Open:
- Session identity: the init exports `XDG_CURRENT_DESKTOP` and
  `XDG_SESSION_DESKTOP` as `river`, overriding the system-wide `umbriel` for
  this session only (CPT-001). river's `.desktop` file has no `DesktopNames`,
  so `river` is our choice. There is no `river-portals.conf`, so portals read
  `portals.conf` (`common`: wlr screencast/screenshot, luciole file chooser).
  river 0.5.2 has wlr-screencopy and ext-image-copy-capture. `xdg.nix` notes
  that `river` must stay out of its `desktops` list. ISS-001 (removing the
  global) stays open.
- Autostart: the user added noctalia, `vicinae server --replace` and
  `1password --silent` to the init, before the orrery tools' env. signal is
  not in it (umbriel's list has it).
- Environment: umbriel's `[environment]` table differs from the system-wide
  variables only in `ELECTRON_OZONE_PLATFORM_HINT` (`wayland` vs `auto`, which
  picks wayland in a Wayland session). Nothing to add.
- Unverified: noctalia reads `XDG_CURRENT_DESKTOP` and has umbriel IPC. Under
  `river` it should take its generic path; check the bar's workspace and
  window widgets at the next login.
- orrery.service, which would replace the loop.

### river pinned to main (2026-12-06)

Why: orrery (`IMP-062`) publishes its contexts as workspaces over
`river-workspace-v1`, which only river main has. river re-exports them as
`ext-workspace-v1`, which Noctalia's bar reads.

Built: one pin, in orrery's flake (`river` binding: main `f2be3c4`,
`0.6.0-dev`, plus the `river-workspace-v1.xml` upstream does not install).
orrery now exports it as `packages.<system>.river` (orrery `941a049`). This
flake takes orrery as an input (`github:davidlee/orrery`, nixpkgs follows ours;
listed in `bin/dev-checkouts`), and the river feature
(`features/compositor.nix`) installs and registers that package as the session.
To re-pin: change orrery's flake, push, `nix flake update orrery` here.

Pushing orrery: its `origin/main` was 142 commits behind. jj refused the push:
five doctrine commits had committer `JJ_EMPTY_STRING` (made where jj had no
user). Rewritten with `jj metaedit --force-rewrite` (trees unchanged);
`stable` moved to `7431764`, and the stable worktree's detached HEAD was
repointed there with `update-ref` (same tree, clean).

Protocol XML (checked): the session's orrery takes `WAYLAND_PROTOCOL_DIRS`
from `<stable>#dev-tools.passthru.devEnv.env` (the init's `nix eval`), which
names orrery's river. The host's river and that one are the same store path
(`vyc5xbvl…-river-0.6.0-dev`). They can differ only if the input's lock and
stable diverge, or orrery's own nixpkgs lock moves away from ours.

Verified: the built river prints `0.6.0-dev +xwayland`;
`share/river-protocols/stable/` has `river-workspace-v1.xml`; the Sleipnir
toplevel evaluates (locked and with local overrides); `features`,
`factories`, `host-meta`, `isolation` and `bin/dev-checkouts-test` pass.

Not yet verified (needs `system-switch` and a river login): `river -version`
in the session, and Noctalia's bar showing one pill per orrery context, which
switches on click.

### Tools rebuilt after a failed start (2026-12-06)

Why: orrery failed to start after its reload key. stable had moved to
orrery `SL-011`, which adds the `com.inuoe.jzon` Lisp library. The init built
the tools once per river session, so the restarted orrery loaded new code with
the old SBCL, which has no jzon. It failed before slynk or any key binding, and
the loop retried about once a second. Stopgap (another session): a user-wide
ASDF entry, `~/.config/common-lisp/source-registry.conf.d/90-orrery-jzon-bridge.conf`,
naming jzon and its dependencies in the store. Delete it after the next river
login.

Built (`~/.config/river/init`, home repo): `build_tools` runs before the
first orrery start and after each start that exits non-zero. A clean exit
(`(orrery:stop)`) restarts on the same tools (the user's choice: no rebuild on
every restart). In the jzon case, the first start on new code fails and the
next one runs on rebuilt tools. A failed build logs
`== orrery tools: build failed; reusing <path>` and keeps the last good tools
(the out-link is only moved on success); with no tools yet, it runs argen as
before. orrery runs in a subshell that evals the exports, so names removed from
`devEnv` do not persist between starts. Installed by rename: the running
session's shell keeps reading the old file, so this takes effect at the next
river login. orrery.service should keep the same behaviour (rebuild when the last
start failed). Untested sketch: `ExecStopPost` sees `$EXIT_STATUS` and can
mark a failure; `ExecStartPre` rebuilds when the mark exists.

Checked: shellcheck clean. The loop, with a stub session exiting 0, 0, 1, 0,
builds before the first start and after the failure only. `build_tools` against stable takes 2.1 s (nothing
to build). A failed build leaves `tools` and `exports` unchanged. The new
tools' SBCL loads jzon from the store with the bridge hidden.

Found (evidence): orrery's env leaks into the clients it spawns, so terminals
in the session have `CL_SOURCE_REGISTRY`, `LD_LIBRARY_PATH` and
`WAYLAND_PROTOCOL_DIRS`. Running a dev-tools SBCL from such a terminal fails:
its wrapper prepends its registry to the inherited one, and ASDF stops with
`Only one inherited configuration allowed`. orrery should remove its own
env vars before it spawns clients (orrery-side; the `LD_LIBRARY_PATH` concern
above is the same issue).
