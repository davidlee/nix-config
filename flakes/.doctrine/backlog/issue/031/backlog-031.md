# ISS-031: Powering the DisplayPort monitor back on does not wake the runtime-suspended RX 9070

<!-- Backlog item body — context, detail, links. The structured, queried fields
     live in the sister `backlog-NNN.toml`; this prose is free-form and is never
     structurally parsed (the storage rule). -->

## Symptom

Sleipnir (RX 9070, Navi 48, card1; Dell U3223QE on DP-3). Power the monitor
off, later power it on: the screen stays dark. On 2026-12-06 it stayed dark
from 02:40 to 13:10 and cost a forced reboot (power key). The machine never
entered S3: no `PM: suspend entry` in that boot's journal.

## Reproduction (2026-12-06, river session, orrery as WM)

Watched `/sys/bus/pci/devices/0000:03:00.0/power/runtime_status` and
`/sys/class/drm/card1-DP-3/status` every 0.5 s.

| time     | event |
|----------|-------|
| 13:38:39 | monitor off; DP-3 `disconnected`, river removes the output |
| 13:38:45 | GPU `suspended` (runtime PM, 6 s later) |
| (later)  | monitor on; screen dark; no kernel DRM event, GPU stays suspended |
| 13:43:28 | user switches to a text VT; the console modeset resumes the GPU (PSP/SMU/DMUB resume) and DP-3 reads `connected` |
| 13:43:52 | user switches back; river re-scans connectors and recreates DP-3; display returns |

Evidence that hotplug alone does not wake the card: it stayed suspended for
the whole off period, through the sysfs `status` reads, and resumed at the
instant of the VT switch. The failing boot shows the same: no DRM event at
13:10 when the monitor was powered on.

Settings at the time: `power/control=auto`, `amdgpu.runpm=-1` (auto), kernel
7.3.7.

## Workaround

Ctrl+Alt+F2 and back to river's VT: forces a modeset, wakes the GPU.

## Fix (applied, pending reboot)

`amdgpu.runpm=0` in `hosts/Sleipnir/machine.nix` boot.kernelParams. For the
current boot: `echo on | sudo tee /sys/bus/pci/devices/0000:03:00.0/power/control`.
Cost: the dGPU stays powered while no display is connected (a few watts).

## To close

After the reboot, confirm `cat /sys/module/amdgpu/parameters/runpm` reads `0`,
then power the monitor off for a few minutes and back on: the display should
return with no VT switch. If it does not, the cause is elsewhere (monitor DP
deep sleep, or river's hotplug handling) — reopen the investigation.

## Not tested

- Whether a newer kernel/amdgpu fixes HPD wake from runtime suspend, which
  would let runtime PM come back.
