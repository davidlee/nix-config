Extends DEC-036 (CLI package filter) to any feature's package list.

A package that is absent or broken on one platform but present on another is filtered at package level: wrap the list in `features/available.nix` (`availableOn`, metadata platforms), and list a package that is `meta.broken` on a system (which `availableOn` cannot see) under that system in `features/platform-skips.nix`, with a probe (DEC-052/056).

Rejected: turning whole features off at host level (loses sibling packages; cannot reach always-on features such as `desktop.core`); a feature per gap with `platforms` (DEC-030) (inflates the tree for one package each).

First use (SL-025, Gungnir, aarch64-linux): `discord` (comms.chat), `spotify` (media.spotify) via `available`; `wl-clicker` (desktop.core) via `platform-skips.nix` `aarch64-linux`. Verified 2026-12-22: all three are fine on x86_64-linux, so Sleipnir's lists are unchanged.