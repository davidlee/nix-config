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
                       ExecStart = <orrery's SBCL> --script %h/dev/orrery/scripts/session.lisp
                       Restart=always, RestartSec=1; [Unit] StartLimitIntervalSec=0
autostart units        as under umbriel, via graphical-session.target
```

- `Restart=always`, not `on-failure`: `(orrery:stop)` exits 0 and is meant
  to restart orrery in a fresh image.
- `StartLimitIntervalSec=0`: giving up leaves a session with no working keys.
- Where orrery's SBCL comes from (open): proposed, orrery's flake exports its
  SBCL with orrery's Lisp libraries as a package, and this flake takes orrery
  as an input for that package only. The unit loads the live checkout in
  `~/dev/orrery`, not a store copy, so a restart picks up edits.
- Session identity: river's `XDG_CURRENT_DESKTOP`. This touches ISS-001
  (identity hard-coded to niri); settle the two together.
- argen stays available as the fallback WM.

## Before this

A first real boot of the River session with orrery under a plain shell loop
in `~/.config/river/init` (the loop is in orrery's README), to see what the
bare session lacks. That boot also serves as orrery's live check. Its
findings feed this item.
