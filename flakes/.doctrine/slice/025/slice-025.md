# Gungnir: graphical aarch64 NixOS guest host for the work Mac

## User Impact

The flake gains a `Gungnir` host (RFC-001's `nixosvm`): an aarch64-linux
NixOS guest you can live in as your main environment, under UTM on the incoming work Mac (an M5). Its
system and home configurations evaluate, and it builds and boots under UTM
on Draupnir (M2). When the M5 arrives, the remaining work is the backend
choice and a disk copy, not flake fixes.

## Context

- IMP-072 (backlog): W7 nixosvm, reshaped to a graphical guest.
- QUE-004 (open question): the guest's shape. Settled so far: graphical,
  lived in, UTM; features close to Sleipnir's, minus games, creative apps
  and anything tied to hardware (answer of 2026-12-22).
- EVD-005: what blocks aarch64-linux evaluation of the desktop selection.
- EVD-006: UTM's QEMU backend runs virgl-accelerated niri on an M2.
- ASM-003: the employer allows a personal VM (not yet checked).
- RFC-001 W7 still describes a headless, SSH-only guest (drift).

## Scope & Objectives

1. **Host.** `hosts/Gungnir/{meta,features,config,machine,home}.nix`;
   discovered by `hosts.nix` automatically. aarch64-linux.
2. **Machine not tied to hardware.** Disks by label, virtio initrd
   modules, systemd-boot at the fallback EFI path, no EFI variables, a raw
   disk image. The disk is meant to boot under either UTM backend and on
   another Mac; this slice proves QEMU with fresh firmware variables, and
   the Apple backend is the M5 follow-up's. zram swap;
   spice-vdagentd and qemuGuest; UTM shares for both backends (virtiofs
   `/mnt/share`, 9p `/mnt/share-9p`, `nofail`). The base's
   `canTouchEfiVariables` becomes `mkDefault` (DEC-019).
3. **Selection.** Import `workstation` + `personal-linux`, as Sleipnir
   does. Leave out: `games.*`, `audio.daw`, `graphics.{paint,modelling,cad}`,
   `virt.{capsule,qemu}` (KVM), `hardware.*` peripherals, `audio.alarm`,
   `system.bootvine`, `satan.*`, `attention.goad`, `session.snooze`,
   `audio.{speech,mpd}`, `services.{avahi,printing,scanning,webserver}`,
   `ai.antigravity` (x86_64 only), argen. Default session river (orrery);
   sway as the fallback.
4. **Shared fixes.** The `smolvm` overlay moves from Sleipnir's host config
   into `virt.sandbox` (DEC-016). Snooze is turned off in the host (no
   profile split).
5. **aarch64-linux evaluation fixes** (EVD-007): `discord` and `spotify`
   through `available`; `wl-clicker` through an `aarch64-linux` entry in
   `platform-skips.nix` with a probe (DEC-132); zmux lock bump to
   a revision containing `8f0d672` (declares aarch64-linux), in its own
   commits: done by the user, `1c0cd76` (`a76af15a`, `59fabe2c`).
6. **Verification.** `just drvs` evaluates Gungnir; the drv gate shows
   Sleipnir and Draupnir unchanged across the shared fixes (the zmux bump
   witnessed by the lock check); `just gate` green; system and home evaluate from
   the pushed GitHub revision with no local overrides.
7. **Build and boot on Draupnir.** Install Gungnir in a UTM (QEMU backend)
   VM on Draupnir from the pushed revision, bootstrap `$HOME` and orrery,
   and activate the home. Done when a river session runs with orrery
   driving it. sway is for recovery only.
8. **Governance.** Revise RFC-001 W7 and related lines (direct prose edit);
   raise a REV for SPEC-002:421.

## Non-Goals

- Choosing the UTM backend (Apple Virtualization vs QEMU) and moving the
  guest to the M5.
- Guest DNS: DHCP for now; ControlD later (QUE-004, POL-001).
- A `Gungnir+off` coverage target and the isolation check.
- Clipboard bridging, multiple displays, dynamic resize.
- Gateway credentials without a TPM, and `op` on aarch64-linux: noted as
  risks, verified after install.
- aarch64 ports of `satan` and `goad`.
- Checking the employer's VM policy (ASM-003): the user does this.

## Summary

| risk / unknown | note |
|---|---|
| river/orrery under virgl | untested (EVD-006 proved niri); sway is the fallback |
| aarch64 cache misses | zmx and own inputs build in the guest; may be slow on Draupnir |
| orrery's tools on aarch64 | built by the river init at first start; no argen fallback |
| gateway credentials use TPM2 | the guest may have none; out of scope, flagged |

**Done when:** objective 6 holds, RFC-001 W7 is revised, and Gungnir
boots to river on Draupnir.

## Follow-Ups

- Backend test on the M5 and the disk move (QUE-004).
- Clipboard and display work after install.
- Close IMP-072 when this ships.
