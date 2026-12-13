# Host-only packages built in agents (hcom, the shared mailbox build), kept
# apart from agentsOverlay, which carries the agent CLIs. Home evaluations
# apply it after llm-agents' overlay, whose own hcom it must replace: host and
# jails run one hcom build. overlays/agents.nix composes it for legacyPackages.
# A function of system for the reason overlays/agents.nix gives.
{inputs}: system: _: _: {
  inherit (inputs.agents.packages.${system}) hcom hcom-env hcom-run;
}
