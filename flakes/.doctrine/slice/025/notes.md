# Notes SL-025: nixosvm: graphical aarch64 NixOS guest host for the work Mac

Durable per-slice scratchpad — tracked in git. The place to lift anything from a
disposable phase sheet (`.doctrine/state/.../phase-NN.md`) that must survive
`rm -rf` before the slice close-out audit harvests it.

## Harvest
<!-- single-copy: updated in place each harvest; ids only, never restated content -->
fresh-as-of: 2026-12-23 · PHASE-04 in_progress (user installing on Draupnir) · 36c0b1c9

### Produced
- Scope + design locked: slice-025.md, design.md (run dr-01a29d5a…, rev 62); research/research.md (disposable)
- plan.toml + plan.md: four phases (shared fixes → host → governance/push → Draupnir boot); RV-050 F-1/F-3/F-5 transcribed (PHASE-03 EX-4; PHASE-04 EX-1..4); phase sheets materialised
- PHASE-01 shared fixes: ef136483; CHR-037 (wl-clicker recheck). Drv gate: no change from the fixes (one moved home line = concurrent postal commit, archive-copy proof). VT judged by agent (ISS-005)
- PHASE-02 Gungnir host: 8ec02aad (+README). V1, V2b, V5, V6, V7 hold. satan: 5 lines needed to evaluate; runner kept off by intent (needs capsule room). stateVersion 26.11 kept: identical defaults to 27.05 for this selection
- PHASE-03: RFC-001 W7 revised; REV-025 (proposed, SPEC-002; applied at /reconcile); pushed 48d8638d; V4 ✓ (system v35gpmja…, home rn3dvalyw…); V9 ✓ orrery c8c9efb6 dev-tools jj5bcag0…
- install/ (README, install-root.sh, post-install.sh, bootstrap-home.sh): run from Draupnir over ssh -A
- RV-050: Codex design review, 13 findings, concluded; F-1, F-3, F-5 routed `demonstrate` (plan must transcribe into exit criteria)
- DEC-132 (available/platform-skips for every feature); EVD-007 (aarch64 re-probe); QUE-004 answers appended; ISS-033 (nudge button umbriel-only)
- Outside this repo's slice commits: zmux `8f0d672` pushed (agent); zmux bump `a76af15a`, `59fabe2c` (user)

### Learned
- mem.fact.flakes.probe-broken-manual
- mem.fact.flakes.deploy-local-override
- mem.fact.doctrine.design-sections-sort-by-id
- mem.pattern.flakes.drv-gate-pin-moving-checkout

### Open
- QUE-004 (backend, DNS: inq-dns deferred, DHCP for now)
- ASM-003 (employer VM policy, user checks)
- RV-050 F-1, F-3, F-5 (demonstrate; criteria in plan, unrun)
- **Gap in V4 (F-3's fetch-prerequisite clause):** a fresh install fails without GitHub SSH: `nixos-install` runs `nix flake metadata`, which fetches the private `fleet` input (git+ssh oubliette-fleet), though Gungnir selects nothing using it (capsule, postgres-backup off). V4 passed on Sleipnir via the agent and git cache. Workaround: agent forwarding (install/README). Open: whether evaluation alone also needs it (test was cache-polluted); durable fix candidates: make the guest independent of private inputs, or document SSH as an install prerequisite. Backlog item to raise at audit.
- research advisory reports drift from slice-025.md/design.md only (no code drift); not restamped
- ISS-033

## Draupnir install (PHASE-04 handoff)

Revisions: `<rev>` = `3b62253a51e745b322dbe3f364dd97ca9951743f` (nix-config; rustdesk off on Gungnir after install try 2 OOM'd building it, PHASE-04 F-a/F-b). Was `48d8638d` (pushed; V4 ✓). Home drvs unchanged by `3b62253a` (drv gate).
`<orrery-rev>` = `c8c9efb6bcd836fe4cfd992dbe05a44b28633e85` (GitHub `stable`; V9 ✓). Local `stable`
(ccef8547) was ≥10 commits ahead and unpushed at handoff, so the guest uses GitHub's.

Procedure and scripts: `install/` (README.md, install-root.sh, bootstrap-home.sh), run from Draupnir over SSH.

Checklist (all must pass):
1. ISO detached: the disk boots through systemd-boot.
2. A NEW UTM VM (fresh firmware variables) attached to the same raw disk also boots.
3. The home activation succeeds.
4. The greeter preselects river; `~/.config/river/init` starts orrery (`~/.local/state/orrery/session.log`
   shows `orrery: managing`); orrery's bindings open a terminal and move focus between two windows.
   The first start builds orrery's tools: slow on Draupnir. sway does not count.
5. With a UTM shared directory set: `ls /mnt/share-9p` mounts it.
