# Notes SL-025: nixosvm: graphical aarch64 NixOS guest host for the work Mac

Durable per-slice scratchpad — tracked in git. The place to lift anything from a
disposable phase sheet (`.doctrine/state/.../phase-NN.md`) that must survive
`rm -rf` before the slice close-out audit harvests it.

## Harvest
<!-- single-copy: updated in place each harvest; ids only, never restated content -->
fresh-as-of: 2026-12-23 · PHASE-03 done, pushed 48d8638d; next PHASE-04 (user boots on Draupnir)

### Produced
- Scope + design locked: slice-025.md, design.md (run dr-01a29d5a…, rev 62); research/research.md (disposable)
- plan.toml + plan.md: four phases (shared fixes → host → governance/push → Draupnir boot); RV-050 F-1/F-3/F-5 transcribed (PHASE-03 EX-4; PHASE-04 EX-1..4); phase sheets materialised
- PHASE-01 shared fixes: ef136483; CHR-037 (wl-clicker recheck). Drv gate: no change from the fixes (one moved home line = concurrent postal commit, archive-copy proof). VT judged by agent (ISS-005)
- PHASE-02 Gungnir host: 8ec02aad (+README). V1, V2b, V5, V6, V7 hold. satan: 5 lines needed to evaluate; runner kept off by intent (needs capsule room). stateVersion 26.11 kept: identical defaults to 27.05 for this selection
- PHASE-03: RFC-001 W7 revised; REV-025 (proposed, SPEC-002; applied at /reconcile); pushed 48d8638d; V4 ✓ (system v35gpmja…, home rn3dvalyw…); V9 ✓ orrery c8c9efb6 dev-tools jj5bcag0…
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

## Draupnir install (PHASE-04 handoff)

Revisions: `<rev>` = `48d8638d2c2a0279d0a78183488a7dd4b5cd66fe` (nix-config, pushed; V4 ✓).
`<orrery-rev>` = `c8c9efb6bcd836fe4cfd992dbe05a44b28633e85` (GitHub `stable`; V9 ✓). Local `stable`
(ccef8547) was ≥10 commits ahead and unpushed at handoff, so the guest uses GitHub's.

```
UTM → New VM → Virtualize → Linux, QEMU backend
  12 GB RAM, 6 cores, 64 GB disk, RAW image (not qcow2), display virtio-gpu-gl-pci, shared network
  boot: NixOS minimal aarch64 ISO (unstable)

# guest, root on the ISO
parted /dev/vda -- mklabel gpt
parted /dev/vda -- mkpart ESP fat32 1MiB 1GiB
parted /dev/vda -- set 1 esp on
parted /dev/vda -- mkpart nixos ext4 1GiB 100%
mkfs.vfat -n boot /dev/vda1 ; mkfs.ext4 -L nixos /dev/vda2 ; udevadm settle
mount /dev/disk/by-label/nixos /mnt
mkdir -p /mnt/boot && mount -o umask=077 /dev/disk/by-label/boot /mnt/boot
nixos-install --flake 'github:davidlee/nix-config/48d8638d2c2a0279d0a78183488a7dd4b5cd66fe?dir=flakes#Gungnir'
nixos-enter --root /mnt -c 'passwd david'
test -f /mnt/boot/EFI/BOOT/BOOTAA64.EFI && echo FALLBACK-OK          # checklist 1 (F-5)

# shut down; detach the ISO; boot. Checklist 1: it boots via systemd-boot.

# console (Ctrl-Alt-F2, not the greeter), as david
cd ~
git clone --no-checkout --separate-git-dir="$HOME/.cfg" https://github.com/davidlee/nix-config.git ~/.cfg-tmp
mv ~/.cfg-tmp/.git ~/.git && rmdir ~/.cfg-tmp
git config core.worktree "$HOME"
git config status.showUntrackedFiles no
git reset 48d8638d2c2a0279d0a78183488a7dd4b5cd66fe
git restore -- .
git clone https://github.com/davidlee/orrery.git ~/dev/orrery
git -C ~/dev/orrery worktree add .worktrees/stable c8c9efb6bcd836fe4cfd992dbe05a44b28633e85
home-manager switch --flake 'github:davidlee/nix-config/48d8638d2c2a0279d0a78183488a7dd4b5cd66fe?dir=flakes#david@Gungnir'
                                                                   # checklist 3 (F-3); the CLI is in david's
                                                                   # packages (modules/nixos/user.nix)
# log out; greeter → river (preselected)
```

Checklist (all must pass):
1. ISO detached: the disk boots through systemd-boot.
2. A NEW UTM VM (fresh firmware variables) attached to the same raw disk also boots.
3. The home activation succeeds.
4. The greeter preselects river; `~/.config/river/init` starts orrery (`~/.local/state/orrery/session.log`
   shows `orrery: managing`); orrery's bindings open a terminal and move focus between two windows.
   The first start builds orrery's tools: slow on Draupnir. sway does not count.
5. With a UTM shared directory set: `ls /mnt/share-9p` mounts it.
