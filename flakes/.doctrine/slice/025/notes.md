# Notes SL-025: nixosvm: graphical aarch64 NixOS guest host for the work Mac

Durable per-slice scratchpad — tracked in git. The place to lift anything from a
disposable phase sheet (`.doctrine/state/.../phase-NN.md`) that must survive
`rm -rf` before the slice close-out audit harvests it.

## Harvest
<!-- single-copy: updated in place each harvest; ids only, never restated content -->
fresh-as-of: 2026-12-22 · PHASE-02 done (8ec02aad), status started; next PHASE-03 (needs push go-ahead)

### Produced
- Scope + design locked: slice-025.md, design.md (run dr-01a29d5a…, rev 62); research/research.md (disposable)
- plan.toml + plan.md: four phases (shared fixes → host → governance/push → Draupnir boot); RV-050 F-1/F-3/F-5 transcribed (PHASE-03 EX-4; PHASE-04 EX-1..4); phase sheets materialised
- PHASE-01 shared fixes: ef136483; CHR-037 (wl-clicker recheck). Drv gate: no change from the fixes (one moved home line = concurrent postal commit, archive-copy proof). VT judged by agent (ISS-005)
- PHASE-02 Gungnir host: 8ec02aad (+README). V1, V2b, V5, V6, V7 hold. satan: 5 lines needed to evaluate; runner kept off by intent (needs capsule room). stateVersion 26.11 kept: identical defaults to 27.05 for this selection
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
- research advisory reports drift from slice-025.md/design.md only (no code drift); not restamped
- ISS-033
