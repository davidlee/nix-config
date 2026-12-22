run, home-switch and darwin-switch pass `local_override` (justfile:141,153,239), which includes `--override-input agents path:./agents`. So Sleipnir and Draupnir deploy `agents` from the working tree; bumping the root lock's `agents` pin changes nothing they deploy, and `just drvs` (same override) measures exactly that.

Two consumers read the committed pin instead: a fresh install from `github:davidlee/nix-config?dir=flakes` (no checkout, no override), and the `agents` registry alias each host publishes (features/agents.nix:5-20) for `nix shell agents#…`.

zmux is a follow (`zmux.follows = "agents/zmux"`): bump it in agents/ (`nix flake update zmux`), commit, push, then `nix flake update agents` at the root. Found in SL-025 RV-050 F-4/F-11.