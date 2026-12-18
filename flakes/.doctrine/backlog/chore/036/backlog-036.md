# CHR-036: Remove hcom packages and the hcom-run path

<!-- Backlog item body — context, detail, links. The structured, queried fields
     live in the sister `backlog-NNN.toml`; this prose is free-form and is never
     structurally parsed (the storage rule). -->

postal SL-004 (2026-12-18/19) replaced the `hcom-run` start path: the zsh `claude`, `codex` and `pi` functions now come
from postal's `share/postal/postal.zsh` and pass `ZMX_NEW_RUNNER='postal-run <harness>'` (zmux DEC-022). Nothing starts a
harness through `hcom-run` any more. The user decided this removal is a ~/flakes item (postal SL-004 inq-7).

What remains (grep for `hcom`, 2026-12-19):

- `agents/hcom.nix`, `agents/hcom-run.nix`, `agents/hcom-env.nix`, `agents/hcom-tools-test.nix`, their entries in
  `agents/flake.nix`
- `overlays/agents-host.nix`, `hosts.nix`, `features/terminal.nix`: the host packages
- `~/.config/zsh/functions.zsh`: the `hcom()` function (after the postal block, ~line 191)

Before removing: confirm the user no longer uses `hcom` itself (only the `hcom-run` start path is dead for certain).
Source: postal RV-030 F-7.
