# Implementation Plan SL-025: Gungnir: graphical aarch64 NixOS guest host for the work Mac

Prose companion to `plan.toml`. Narrative only — no queried data lives here
(the storage rule); the phase list, criteria, verification, and links are
authored in the TOML. Use this for the plan's rationale and sequencing.
<!-- Reference forms: `lib:reference/glossary.md` § reference forms. -->

## Overview

Four phases. The first two change code and are proved by the drv gate. The
third publishes and proves the published revision. The fourth is the user's
install on Draupnir.

```
PHASE-01 shared fixes ──▶ PHASE-02 Gungnir host ──▶ PHASE-03 governance + push ──▶ PHASE-04 boot (user)
 drv diff: empty           drv diff: only +Gungnir     V4 from GitHub, V9 orrery      V8 checklist 1-5
```

## Sequencing & Rationale

**Shared fixes before the host.** The design's invariant is that Sleipnir
and Draupnir derivations do not move. With no Gungnir host present, the
shared fixes must leave `just drvs` byte-identical: any line that differs
is a defect. Once Gungnir is added, the only allowed difference is added
Gungnir lines. Two phases give two clean diffs instead of one mixed diff
where a changed Sleipnir line could hide among new ones.

**The zmux bump is already done.** It is witnessed by the lock check
(design V2a), taken as PHASE-01's entry, with the drv baseline captured
after it and before any `.nix` edit.

**The wl-clicker probe sits with the shared fixes.** It is the mechanism
behind the platform skip (DEC-052, DEC-056). Its live row is forced once
by `nix eval .#workaroundProbes` (V7, first half), since the gate only
exercises probe fixtures. The second half of V7 (Gungnir omits the
package) needs the host, so it is in PHASE-02.

**Governance with the push.** The RFC-001 edit and the SPEC-002 REV do not
affect evaluation, so they ride in the revision that is pushed. The push
needs the user's go-ahead (EN-2). V4 must run against that pushed revision,
and the install uses the same revision; so V4, V9 and the handoff form one
phase.

**The boot is its own phase.** The user performs it. Its exit criteria
transcribe the three routed findings from RV-050:

| finding | where | criterion |
|---|---|---|
| F-1 (no path to a usable orrery session) | PHASE-04 EX-4 | orrery drives keys, terminal, focus |
| F-3 (published system and home not both evaluated) | PHASE-03 EX-4, PHASE-04 EX-3 | V4 both drvPaths from `<rev>`; home activates at `<rev>` |
| F-5 (no proven disk handoff) | PHASE-04 EX-1, EX-2 | BOOTAA64.EFI; ISO-detached boot; fresh-firmware boot |

## Notes

- **Verification modes.** The design adds no committed tests: the mechanisms
  are already covered by `features-test.nix` and `probes-test.nix` under
  `just gate`. VT rows are keyword floors on the changed source. The
  evaluation checks (drv diffs, V4–V7, V9) are agent-run one-offs (VA),
  recorded in phase sheets. The boot checks are the user's (VH).
- **Evaluation-dependent edits.** Two PHASE-02 details are settled by
  evaluation, not by reading: which `feature.satan.*` lines are needed, and
  whether any `media.spotify` client fails on aarch64-linux (DEC-132 filter
  if so).
- **Commits.** One per code phase, explicit paths (AGENTS.md). The SL-025
  records land in their own commit before PHASE-01 (no `.nix` change, so the
  drv baseline is unaffected).
