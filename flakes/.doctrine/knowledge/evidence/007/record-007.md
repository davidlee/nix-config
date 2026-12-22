# EVD-007: nixosvm aarch64-linux evaluation re-probe (2026-12-22)

Supersedes the partial list in EVD-005, which stopped at zmux. Method and
full table: SL-025 `research/research.md` § Thread 3 (disposable). In short:

| blocker | site | kind |
|---|---|---|
| smolvm undefined | features/virt.nix:13 | coupling: feature needs a Sleipnir host overlay |
| wl-clicker broken | features/desktop/core/wayland_packages.nix:27 | package |
| canTouchEfiVariables true | modules/nixos/boot.nix:8 | base assumes NVRAM |
| satan-attrd (home) | features/satan/attrd.nix:32 | no aarch64-linux output |
| discord | features/comms.nix:16 | not on aarch64-linux |
| spotify | features/media.nix:66 | assumed (feature turned off before reaching it) |
| zmux | agents/flake.nix:38; ~/dev/zmux systems | no aarch64-linux output |
| argen | features/compositor.nix:177 | no aarch64-linux output |

Changed since EVD-005: the system evaluates with satan.* on; only the home
needs satan off.