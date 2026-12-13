# Inject the llm-agents CLIs (codex, claude, gemini, opencode, pi, crush)
# into nixpkgs under their short names, sourced from agents' agentsOverlay so
# the dev-flake path and the system override share one definition. llm-agents
# keeps its own nixpkgs pin (numtide binary cache), not `follows`.
#
# Takes `system` explicitly rather than reading `prev.system`, which would
# force the target pkgs fixpoint from inside the overlay, recursing through
# stdenv bootstrap. The agent packages come from agents' own pkgs and are
# independent of final/prev. Being a function of system, it is not a valid
# `overlays.*` flake output, so hosts.nix applies it directly.
#
# Host-only packages from agents come from overlays/agents-host.nix.
{inputs}: system: final: prev:
(inputs.agents.lib.${system}.agentsOverlay {} final prev)
// (import ./agents-host.nix {inherit inputs;} system final prev)
