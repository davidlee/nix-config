# CHR-037: Recheck wl-clicker on aarch64-linux

<!-- Backlog item body — context, detail, links. The structured, queried fields
     live in the sister `backlog-NNN.toml`; this prose is free-form and is never
     structurally parsed (the storage rule). -->

`wl-clicker` is `meta.broken` on aarch64-linux only (found designing SL-025, DEC-132). `features/available.nix` uses
`availableOn`, which ignores `meta.broken`, so the package is skipped by name in `features/platform-skips.nix`
(`aarch64-linux`). Its probe in `workarounds/default.nix` is `signal = "manual"`: `outPath` throws for a broken package,
so the cache check cannot run (mem.fact.flakes.probe-broken-manual).

Recheck at nixpkgs updates: `nix eval nixpkgs#legacyPackages.aarch64-linux.wl-clicker.meta.broken`. When `false`, drop
the skip entry and the probe row.
