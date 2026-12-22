<!-- doctrine:section sec-code-impact -->
## Code impact

| path | change |
|---|---|
| `agents/flake.lock`, `flake.lock` | zmux → `8f0d672` (own commit, first) |
| `hosts/Gungnir/{meta,config,machine,features,home}.nix` | new |
| `modules/nixos/boot.nix` | `canTouchEfiVariables = lib.mkDefault true` |
| `features/virt.nix` | `virt.sandbox` carries `overlays.smolvm` |
| `hosts/Sleipnir/config.nix` | drop `smolvm` from its overlay list |
| `features/comms.nix` | `comms.chat` list through `available` |
| `features/media.nix` | `media.spotify` list through `available` |
| `features/desktop/core/wayland_packages.nix` | system package list through `available` (import it) |
| `features/platform-skips.nix` | `aarch64-linux = ["wl-clicker"]`; header comment |
| `workarounds/default.nix` | `wl-clicker` probe, `signal = "manual"` |
| `.doctrine/backlog/` | new chore: recheck wl-clicker on aarch64-linux (the probe's `issue`) |
| `.doctrine/rfc/001/rfc-001.md` | W7 and related lines, as prose (Governance revisions) |
| REV (new, applied at `/reconcile`) | SPEC-002:421-422: the headless-profile question becomes moot |
| `README.md` | host table / § Hosts: add Gungnir (if the README lists hosts) |

Not changed: `hosts.nix` (discovery is automatic), `host-meta.nix`,
`features.nix`, the profiles, `justfile`.

<!-- doctrine:section sec-governance -->
## Governance revisions

RFC-001 W7 describes a guest this slice does not build. Revise it to the
graphical guest:

| record | current text | revision |
|---|---|---|
| RFC-001:13, :199 (W7) | `nixosvm`, headless, SSH-only, `headless` profile, on a personal M2 | Gungnir: graphical, lived in, UTM on the work Mac; `workstation` + `personal-linux`; see SL-025 |
| RFC-001:117 | `headless.nix`, "what nixosvm takes" | drop the claim (no headless profile is planned) |
| RFC-001:16 | the work Mac is darwin with no personal tooling | note ASM-003: a personal guest runs on it |
| RFC-001:~92-99 (dev checkouts) | "the VM must not reach" the dev-checkout inputs | Gungnir reaches panopticon and postal through `personal-linux` (`attention.behaviour`, `agents.postal`), **from the lock** (GitHub). The rule becomes: the guest never needs a local checkout to evaluate (V4 proves this) |
| RFC-001:163 | aarch64 hosts are evaluation-only: "nothing is built" | the automated gate stays evaluation-only; a guest builds itself at install (V8) |
| SPEC-002:421-422 | open question: headless profile for the aarch64 guest | resolve as moot (SL-025) |
| DEC-042, DEC-044 context | "W7's headless guest/profile" | left as history: context records why a decision was taken, and stays as written |

An RFC is a discussion record, not governance, and a REV cannot target one
(the typed `revises` rows accept SPEC, PRD, REQ, ADR, POL and STD). So
RFC-001 is edited directly as prose, in this slice. SPEC-002:421 is a
spec, so it changes through a REV, which `/reconcile` applies. IMP-072
closes when the slice closes.

<!-- doctrine:section sec-host -->
## The Gungnir host

`hosts.nix` treats every directory under `hosts/` with a `meta.nix` as a
host (`hosts.nix:41-49`). Gungnir needs no edit there. Its directory:

```
hosts/Gungnir/
├── meta.nix      kind nixos, system aarch64-linux, home true (DEC-039 schema)
├── features.nix  profiles + host selection (see Selection)
├── config.nix    system entry point: base, machine, stateVersion, default session
├── machine.nix   the virtual machine (see Machine)
└── home.nix      home entry point: modules/home/linux + identity
```

There is no `hardware-configuration.nix`: `meta.system` already sets
`nixpkgs.hostPlatform` (`hosts.nix:82-85`), and the rest of what
`nixos-generate-config` would write is in `machine.nix`, written by hand
(DEC-019).

```nix
# hosts/Gungnir/meta.nix
{
  kind = "nixos";
  system = "aarch64-linux";
  home = true;
}
```

```nix
# hosts/Gungnir/config.nix
_: {
  system.stateVersion = "26.11"; # the release this host was first installed with
  services.displayManager.defaultSession = "river"; # preselected at the greeter
  imports = [
    ./machine.nix
    ../../modules/nixos # the base (DEC-027)
  ];
}
```

```nix
# hosts/Gungnir/home.nix
{username, ...}: {
  imports = [../../modules/home/linux];
  home = {
    inherit username;
    homeDirectory = "/home/${username}";
    stateVersion = "26.11";
  };
}
```

Not carried over from Sleipnir: `dns.nix` (ControlD, Private, DEC-029),
`oom.nix` (Sleipnir's UIDs and compositors, IMP-022), `doctor.nix`, the
`rtcwake` sudo rule (only snooze needs it), the IPv4 `gai.conf` preference
(a fix for Sleipnir's ISP), and Sleipnir's own overlays (`llama-prism`,
`whisper-rocm`). DNS is DHCP's until QUE-004 settles it.

The session names on Gungnir are `river` and `sway` (checked on the probe
host).

<!-- doctrine:section sec-machine -->
## Machine

`machine.nix` describes a UTM virtual machine with no binding to one Mac
or one backend, so the same disk image boots under the QEMU backend
(proven, EVD-006) or the Apple backend (untested), and moves to the M5.

```nix
# hosts/Gungnir/machine.nix
# What Gungnir is: a UTM guest on a Mac (DEC-019). No hardware binding,
# so one disk boots under UTM's QEMU or Apple backend and on another Mac.
_: {
  boot = {
    # The fallback path (EFI/BOOT/BOOTAA64.EFI) needs no NVRAM entry, so
    # the disk boots wherever it is attached.
    loader.efi.canTouchEfiVariables = false;
    initrd.availableKernelModules = ["virtio_pci" "virtio_blk" "virtio_scsi" "virtio_net" "virtio_gpu" "xhci_pci" "usbhid"];
  };

  fileSystems = {
    "/" = {device = "/dev/disk/by-label/nixos"; fsType = "ext4";};
    "/boot" = {device = "/dev/disk/by-label/boot"; fsType = "vfat"; options = ["fmask=0077" "dmask=0077"];};
    # UTM's shared directory, tag "share": virtiofs under the Apple
    # backend, 9p (VirtFS) under QEMU. Only one exists at a time; nofail
    # and automount keep the absent one from blocking boot. Drop the
    # unused one when QUE-004 settles the backend.
    "/mnt/share" = {device = "share"; fsType = "virtiofs"; options = ["nofail" "x-systemd.automount"];};
    "/mnt/share-9p" = {device = "share"; fsType = "9p"; options = ["trans=virtio" "version=9p2000.L" "nofail" "x-systemd.automount"];};
  };

  zramSwap.enable = true; # no swap partition to size or move

  # Guest agents. spice-vdagentd: clipboard and resize under QEMU (the
  # per-session agent does not run under a non-GNOME Wayland session,
  # EVD-006). qemuGuest: host-side shutdown and status. Both idle under
  # the Apple backend.
  services.spice-vdagentd.enable = true;
  services.qemuGuest.enable = true;
}
```

**Base change (DEC-019).** `modules/nixos/boot.nix:8` changes from
`efi.canTouchEfiVariables = true` to `lib.mkDefault true`. The base then
states a default, and a machine states its fact. Sleipnir keeps `true`, so
its derivation is unchanged.

**Disk layout** (installer, by hand): GPT; partition 1 is a 1 GiB ESP
labelled `boot` (vfat); partition 2 is the rest, labelled `nixos` (ext4).
Labels, not UUIDs, so a reformatted or copied disk still matches. The
image is **raw**: UTM's Apple backend imports raw images only, and the
Apple backend needs its UEFI boot mode for a graphical Linux guest. Both
are settings of the M5 follow-up, unproven here.

`systemd-boot.graceful` is deliberately not set: it would hide an ESP
error at install time, the one place the fallback-path claim can fail
visibly.

<!-- doctrine:section sec-overview -->
## Overview

**What changes.** The flake gains a third host, **Gungnir**: an
aarch64-linux NixOS guest for UTM on a Mac, lived in as the main desktop.
RFC-001 calls it `nixosvm` (W7). Gungnir takes Sleipnir's two profiles
(`workstation`, `personal-linux`) and leaves out games, creative apps and
everything bound to Sleipnir's hardware or home LAN.

**Why it is more than a new directory.** Four places assume that every
Linux host is Sleipnir (an x86_64 machine on bare metal). Each one fails
Gungnir's evaluation (EVD-007):

| assumption | where | fix |
|---|---|---|
| a workstation feature's package comes from Sleipnir's host overlay | `virt.sandbox` needs `smolvm` | overlay moves into the feature (DEC-016) |
| every machine has writable EFI variables | `modules/nixos/boot.nix:8` | `mkDefault`; Gungnir sets `false` (DEC-019) |
| every package exists on every Linux | `discord`, `spotify`, `wl-clicker` | package filter (DEC-132) |
| our own inputs build for x86_64-linux | zmux | zmux `8f0d672` declares aarch64-linux (pushed) |

**Boundary.** This slice ends when Gungnir evaluates beside Sleipnir and
Draupnir with their derivations unchanged, and boots to a river session in
UTM on Draupnir (the M2). The backend choice, the move to the M5, guest DNS
and clipboard/display work come after.

```mermaid
flowchart LR
  subgraph flake["~/flakes"]
    P1[profiles/workstation] --> S[Sleipnir<br/>x86_64-linux]
    P2[profiles/personal-linux] --> S
    P1 --> G[Gungnir<br/>aarch64-linux]
    P2 --> G
    F[features/*<br/>available + platform-skips] --> P1
    B[modules/nixos base] --> S
    B --> G
  end
  Z[(zmux input)] --> F
  G -. installed in .-> U[UTM QEMU VM<br/>on Draupnir, later the M5]
```

The diagram shows that Gungnir shares everything with Sleipnir except
its host directory. That is why the fixes land in shared code and must
leave Sleipnir's derivations unchanged.

<!-- doctrine:section sec-risks -->
## Risks and open assumptions

| item | kind | handling |
|---|---|---|
| river (orrery) under virtio-gpu with virgl is untested; EVD-006 proved niri | risk | river is the exit criterion. sway is for recovery and diagnosis only. If river fails, V8 stays open until it is fixed or the user changes the exit |
| orrery's tools (SBCL, its flake's `dev-tools`) on aarch64-linux | risk | the river init builds them at first start, and if that fails it falls back to argen, which Gungnir lacks. Found at V8 step 4; fix in orrery |
| the session identity is `orrery` (`features/desktop/core/wayland.nix:14-15`, `09c9bf63`; ISS-001 resolved) | accepted | right for Gungnir's default river session; wrong only under the sway fallback (recovery) |
| our inputs may not build on aarch64-linux (zmx "not yet built on an aarch64 host") | risk | found at V8; fix in the input's repo |
| zmux main (`1c0cd76`) is green on aarch64-darwin only by skipping some tests | known (user, 2026-12-22) | the user fixes them later on Draupnir; outside this slice |
| moving the smolvm overlay changes overlay order on Sleipnir | assumption: order-independent | the drv gate (V2) proves it |
| the in-place `available` filter keeps Sleipnir's lists byte-identical | assumption | V2 |
| gateway credentials (TPM2, DEC-048) and `op` in the guest | out of scope | noted for the M5 move |
| Apple backend boot, virtiofs | unproven | the M5 follow-up (QUE-004) |
| guest DNS | deferred (inq-dns) | DHCP; ControlD needs POL-001 handling (IMP-002) |
| the employer's VM policy (ASM-003) | out of scope | the user checks before the M5 move |

<!-- doctrine:section sec-selection -->
## Selection

Gungnir's `features.nix` follows Sleipnir's shape: two profiles, then
plain host definitions that override the profiles' `mkDefault`s
(ADR-001 D3). A feature not named is off (tree default).

```nix
# hosts/Gungnir/features.nix
# Gungnir's feature selection: Sleipnir's profiles, without games, creative
# apps, and anything bound to Sleipnir's hardware or home LAN.
{
  imports = [
    ../../features/profiles/workstation.nix
    ../../features/profiles/personal-linux.nix
  ];

  # A guest has no RTC wake (workstation default).
  feature.session.snooze.enable = false;

  # No aarch64-linux outputs: satan-attrd and goad (EVD-007). The system
  # half of satan evaluates; the home half does not, so the whole area is off.
  feature.satan = {
    harness.enable = false;
    attrd.enable = false;
    runner.enable = false;
    malebolge.enable = false;
    postgres-backup.enable = false;
    screwtape.enable = false;
  };
  feature.attention.goad.enable = false;

  feature.services.postgresql.enable = true;
  feature.media.obs.enable = true;
  feature.editor = {
    zed.enable = true;
    lem.enable = true;
  };
  feature.notes.joplin.enable = true;
  feature.ai.claude-desktop.enable = true;

  feature.desktop.greeter.enable = true; # default session in config.nix
  feature.desktop-shell = {
    noctalia.enable = true;
    walker.enable = true;
  };
  feature.compositor = {
    river.enable = true; # orrery's river: the default session
    sway.enable = true; # the cheap fallback
  };
}
```

Left out by not naming them (off by default): `games.*`, `audio.{daw,
alarm,speech,mpd}`, `graphics.{paint,modelling,cad}`, `virt.{capsule,qemu}`
(KVM), `hardware.*`, `system.bootvine`, `services.{avahi,printing,scanning,
webserver}`, `ai.antigravity` (declares x86_64-linux only), every other
compositor.

**Checked, not a problem:** `attention.nudge` stays on (personal-linux).
It runs from `~/flakes`, which the `$HOME` bootstrap creates (V8). Its
notification button is umbriel-only and fails under river, as it does on
Sleipnir (ISS-033). `audio.dictate` stays on (workstation). It
evaluates; whether a guest microphone works is a run-time question.
`media.spotify` stays on (personal-linux): with `spotify` filtered, its
other clients (`spotifyd`, `spotify-player`, …) remain if they evaluate. If
one does not, it joins the same DEC-132 filter.

Whether each `satan.*` line needs to be written depends on how
`personal-linux` selects them (`mkDefault`, so a plain `false` wins). The
implementation checks this by evaluation, not by reading.

<!-- doctrine:section sec-shared-fixes -->
## Shared fixes

Each fix lands in code Sleipnir also evaluates. **Invariant:** for
Sleipnir and Draupnir, every derivation `just drvs` prints is identical
before and after these fixes (RFC-001:161, the drv gate). The zmux bump is
the one expected exception, and it lands first, in its own commit (see
Verification).

### smolvm overlay moves into `virt.sandbox` (DEC-016)

Current: `virt.sandbox` (`features/virt.nix:5-16`) lists `pkgs.smolvm`,
which exists only because `hosts/Sleipnir/config.nix:14` adds
`overlays.smolvm`. Target: the feature carries its own overlay, as
`services.webserver` does (`features/services.nix:151`):

```nix
{
  name = "sandbox";
  nixos = {inputs, pkgs, ...}: {
    # smolvm is not in nixpkgs: its flake's overlay, beside its only consumer.
    nixpkgs.overlays = [inputs.self.overlays.smolvm];
    environment.systemPackages = with pkgs; [bubblewrap distrobox distrobox-tui smolvm];
  };
}
```

Sleipnir's `config.nix` drops `smolvm` from its overlay list. Sleipnir
selects `virt.sandbox`, so the overlay still applies once. Only the order
of `nixpkgs.overlays` changes. The smolvm overlay only adds `smolvm`, so
no other package changes (the drv gate checks this).

### EFI variables: `mkDefault` in the base (DEC-019)

See Machine.

### Package-level platform gaps (DEC-132)

| package | feature | gap on aarch64-linux | mechanism |
|---|---|---|---|
| `discord` | `comms.chat` (`features/comms.nix:16`) | `meta.platforms` lacks it | split the list: `discord` goes through `available` |
| `spotify` | `media.spotify` (`features/media.nix:66`) | `meta.platforms` lacks it | same |
| `wl-clicker` | `desktop.core` (`wayland_packages.nix:27`) | `meta.broken` on aarch64 only | `platform-skips.nix` `aarch64-linux = ["wl-clicker"]`, list through `available` |

All three are fine on x86_64-linux (checked 2026-12-22). The filter
runs **in place**: wrap each existing list in `available pkgs [ … ]` and
keep the order of its items. On x86_64 `available` keeps every item, so
the lists, and Sleipnir's derivations, are unchanged. On aarch64 it drops
the item. Moving an item out of its list would reorder `home.packages` and
change `home-manager-path`, so that is not done:

```nix
homeManager = {pkgs, ...}: {
  # available: discord is x86_64-linux only (DEC-132).
  home.packages = available pkgs (with pkgs; [
    beeper
    signal-desktop
    # …unchanged…
    discord
    element-desktop
  ]);
};
```

`wl-clicker` is broken, not missing, so `availableOn` passes it. The skip
needs a probe (DEC-052, DEC-056) in `workarounds/default.nix`:

```nix
{
  attr = ["wl-clicker"];
  pin = "nixpkgs";
  system = "aarch64-linux";
  issue = "CHR-NNN"; # new chore: recheck wl-clicker on aarch64-linux
  reason = "meta.broken on aarch64-linux; outPath throws, so it cannot be probed";
  sites = ["features/platform-skips.nix"];
  signal = "manual";
}
```

`signal = "manual"` because `storePathOf` (`workarounds/probes.nix:86-95`)
reads `outPath`, which throws for a broken package. The `system` enum is `config.systems`, which includes `aarch64-linux`.

### zmux lock bump

`davidlee/zmux` `8f0d672` adds `aarch64-linux` to its `systems` (pushed
2026-12-22). The root does not pin zmux itself: `zmux.follows =
"agents/zmux"` (`flake.nix:117-121`), and the root takes `agents` from
GitHub (`github:davidlee/nix-config?dir=flakes/agents`). So the bump
takes three steps, as the `flake.nix` comment prescribes:

1. In `agents/`: `nix flake update zmux`; commit `agents/flake.lock`.
2. Push that commit. The root's `agents` input reads the published
   repository, so the push needs your go-ahead at execution time.
3. At the root: `nix flake update agents`; commit `flake.lock`.

**Done (2026-12-22, by the user):** `a76af15a` (agents lock: zmux
`16e06e9` → `1c0cd76`, the only node changed), `59ee6798` and `59fabe2c`
(root lock: `agents` → `59ee6798`, zmux follows to `1c0cd76`), pushed.

**Witness:** the root lock resolves zmux, through `agents`, to a revision
that contains `8f0d672` (`git merge-base --is-ancestor`; zmux main is
`1c0cd76` at the time of writing)
(`jq` over `flake.lock`: the `agents` node's `zmux` input → `locked.rev`),
and `agents`' locked rev is the commit from step 1. The bump changes zmux
and everything built from it: `zmx`, `zmx-new`, and the jailed agents,
which take `${zmux}/harness` (`agents/flake.nix:35-40`,
`agents/jailed-agents.nix:541`). The `agents` update may also carry other
`agents/` commits since the last lock. V2a lists those.

<!-- doctrine:section sec-verification -->
## Verification

Evaluation proves the flake side, and a boot on Draupnir proves the guest.
The zmux bump is the only change allowed to move Sleipnir's and Draupnir's
derivations. It is done, and its witness is the lock check V2a, not a drv
comparison (V2a says why that suffices). The drv baseline for the shared
fixes is taken after it.

```mermaid
sequenceDiagram
  participant A as agent (Sleipnir)
  participant G as GitHub (nix-config)
  participant D as Draupnir (M2, UTM)
  Note over A,G: zmux bump done and pushed (a76af15a, 59fabe2c)
  A->>A: lock witness (V2a); just drvs > post-zmux
  A->>A: shared fixes + hosts/Gungnir (git add -N)
  A->>A: just drvs > after; diff post-zmux after
  Note over A: only new Gungnir lines; Sleipnir and Draupnir identical
  A->>A: just gate; one-off checks V5, V6, V7, V9
  A->>G: commit, push
  A->>A: V4: evaluate system + home from the pushed revision, no overrides
  A->>D: hand over install steps and the revision
  D->>D: user: raw-disk VM, install, $HOME + orrery bootstrap, home switch
  D->>D: river session with orrery driving it; fresh-firmware reboot
```

**Evidence the slice must produce:**

| # | check | expected |
|---|---|---|
| V1 | `just drvs` | prints system and home drvPaths for Gungnir |
| V2a | zmux bump (done: `a76af15a`, `59fabe2c`) | the root lock resolves `agents/zmux` to a revision containing `8f0d672` (`1c0cd76`: holds), and `agents` to a commit whose `agents/flake.lock` pins it (`59ee6798`: holds). No pre-bump drv snapshot was taken. None is needed: `a76af15a` changes only zmux's node in the local `agents` tree, which is what Sleipnir and Draupnir deploy from, so any change in their derivations comes from zmux by construction |
| V2b | `just drvs` after the bump vs after the shared fixes | only added Gungnir lines; every Sleipnir and Draupnir line identical |
| V3 | `just gate` | green |
| V4 | `nix eval` of `nixosConfigurations.Gungnir…toplevel.drvPath` and `homeConfigurations."david@Gungnir".activationPackage.drvPath` from `github:davidlee/nix-config/<pushed rev>?dir=flakes`, run on Sleipnir with no `--override-input` | both evaluate. This is the revision the install uses |
| V5 | resolver invoked on Gungnir's module (`import ./features.nix lib` with `hosts/Gungnir/features.nix`, aarch64-linux, classes `nixos` + `homeManager`) | its `off` set contains `games.steam`, `audio.daw`, `graphics.paint`, `satan.attrd`, `attention.goad`, `session.snooze`; no prerequisite refusal |
| V6 | `nixosConfigurations.Gungnir.config.services.displayManager` | `sessionData.sessionNames == ["river" "sway"]`, `defaultSession == "river"` |
| V7 | `nix eval .#workaroundProbes` | the `wl-clicker` row has `system = "aarch64-linux"`, its `issue`, `signal = "manual"`, `storePath = null`. `lib.getName pkgs.wl-clicker == "wl-clicker"` matches the skip. Gungnir's `environment.systemPackages` omits it, and Sleipnir's still has it |
| V8 | boot on Draupnir (below) | see the boot checklist |
| V9 | orrery preflight, before handoff | record `<orrery-rev>`, the `stable` bookmark's commit at handoff. `nix eval` of `github:davidlee/orrery/<orrery-rev>#packages.aarch64-linux.dev-tools.drvPath` succeeds. This is what the river init builds at first start |

**Which closure each check measures.** Sleipnir and Draupnir deploy with
`local_override` (`run`, `home-switch`, `darwin-switch`: `justfile:141,153,239`),
so their deployed derivations read the in-tree `agents`, never the root
lock's `agents` pin. The local gate is therefore the measure of what
those recipes deploy, and the `agents` commits a lock bump carries are
already deployed through the override. Two consumers read the committed
pin instead: a GitHub install (Gungnir, certified by V4), and the `agents`
registry alias each host publishes (`features/agents.nix:5-20`), which
`nix shell agents#…` resolves against the committed root lock. Neither
the local gate nor V4 measures the registry's packages across a bump;
they follow the lock, as they do today.

`just drvs` and `just gate` evaluate the development tree. They substitute
local checkouts (`local_override`, `justfile:13-27`) and pin some
repo-varying fields, so a green V2 says the shared fixes leave the
derivations unchanged. It does not certify the published closure. V4
certifies that, from the exact revision the install consumes.

**No new committed tests.** The behaviour is evaluation, and existing
checks cover the mechanisms: `features-test.nix` (platforms,
prerequisites) and `probes-test.nix` (probe schema, using fixtures). The
live probe row is not exercised by the gate, so V7 forces it once. V5 to
V7 and V9 are one-off evaluations recorded in the phase notes.

### Boot on Draupnir (V8)

The user runs these steps; the agent prepares the commands and two
revisions: `<rev>`, the pushed nix-config commit (V4), and `<orrery-rev>`
(V9). The VM follows EVD-006, with two changes: the disk is
**raw**, not qcow2, because UTM's Apple backend imports raw images only,
and the flake is Gungnir, not a throwaway config.

```
UTM → New VM → Virtualize → Linux, QEMU backend
  12 GB RAM, 6 cores, 64 GB raw disk, display virtio-gpu-gl-pci, shared network
  boot: NixOS minimal aarch64 ISO (unstable)
guest, root on the ISO:
  parted: GPT; 1 GiB ESP; rest
  mkfs.vfat -n boot /dev/vda1 ; mkfs.ext4 -L nixos /dev/vda2 ; udevadm settle
  mount by label at /mnt, /mnt/boot
  nixos-install --flake 'github:davidlee/nix-config/<rev>?dir=flakes#Gungnir'   (sets root's password)
  nixos-enter --root /mnt -c 'passwd david'   (mutableUsers: the user has none yet)
  test -f /mnt/boot/EFI/BOOT/BOOTAA64.EFI     (the fallback loader exists)
shut down; detach the ISO; boot
console (tty, not the greeter), as david:
  $HOME bootstrap: README § New machine, cloning over https (no SSH key yet),
    with `git reset <rev>` in place of its bare `git reset`, then its `git restore -- .`:
    the dotfiles (river init) match the evaluated flake
  orrery: clone to ~/dev/orrery; create .worktrees/stable at <orrery-rev>
  home-manager switch --flake 'github:davidlee/nix-config/<rev>?dir=flakes#david@Gungnir'
greeter → river
```

**Boot checklist** (all must pass):

1. With the ISO detached, the disk boots through systemd-boot.
2. A **new** UTM VM, with fresh firmware variables, attached to the same
   raw disk, also boots. This isolates the fallback-path claim from the
   first VM's NVRAM.
3. The home activation succeeds.
4. The greeter preselects river. After login, `~/.config/river/init`
   starts orrery (its log is at `~/.local/state/orrery/session.log`).
   orrery's key bindings open a terminal and move focus between two
   windows.
5. `/mnt/share-9p` mounts when a UTM shared directory is set.

`stable` runs ahead of the flake's locked orrery by design: the river
init builds the WM from it, while river itself comes from the lock. That
skew is how Sleipnir runs too. V9 checks only that the chosen revision's
tools evaluate on aarch64.

Most of the closure comes from cache.nixos.org (aarch64-linux). Our own
inputs (zmux, orrery and its tools, river, smolvm, the agents) build in the
guest. EVD-006 noted Draupnir's slow network, so a long install is
expected, not a failure. Booting under the Apple backend and virtiofs
stay unproven. The M5 follow-up tests them.

