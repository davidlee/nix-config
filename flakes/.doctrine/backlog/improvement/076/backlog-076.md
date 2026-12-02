# IMP-076: Emacs carries EWM only when compositor.ewm is selected

`flakes/emacs/emacs.nix` added EWM's elisp and `ewm-core.so` (its compositor
dynamic module, built against this Emacs) to every Linux Emacs. Hosts with
`feature.compositor.ewm.enable = false` (Sleipnir) still built EWM on every
home switch: the feature flag reached only the NixOS session module, never
the Emacs package.

## Plan

- `flakes/emacs`: two outputs. `emacs` / `default` without EWM; `emacs-ewm`
  (Linux, when the input is not stubbed) with it.
- `editor.emacs` declares a home-manager option `emacsPackage`, default the
  plain output, used for `home.packages` and `services.emacs.package`.
- `compositor.ewm` requires `editor.emacs`; its homeManager module sets
  `emacsPackage` to `emacs-ewm`, and its NixOS module runs the same output.
  One derivation per host: the session and the daemon share it.

## Notes (2026-12-02)

- `emacs/flake.nix`: `wrap ewm` builds the package list; `emacs = wrap null`
  (emacs.nix's `ewm ? overlays` is false for null, as for an isolation stub),
  `emacs-ewm = wrap ewm` on Linux when the input is real.
- `features/editor/emacs.nix`: `options.emacsPackage`, default `emacs`.
- `features/compositor.nix`: `ewm` requires `editor.emacs`; NixOS
  `programs.ewm.emacsPackage` and HM `emacsPackage` are both `emacs-ewm`.
  A NixOS-only host can no longer select ewm (editor.emacs is HM-only); no
  such host exists, and the session needs the HM config anyway.
- Tests: three factory checks in `hosts.nix` (Sleipnir home = `emacs`; with
  ewm forced on, home = `emacs-ewm` and the session runs the same build).
  Red before: `attribute 'emacs-ewm' missing`.
- Evidence: ewm derivations in Sleipnir's home closure went 2 → 0;
  `coverage."david@Sleipnir+off"` (ewm on) still has 2.
- Not changed: foxmacs elisp ("usable only under EWM") stays in both builds;
  it is cheap and not tied to the EWM module.
- Not addressed: most rebuild time is emacs-git itself (withXwidgets override
  is uncached, `emacs/emacs.nix`), on every emacs-overlay bump.

## Verification

`just gate` and `just coverage` (incl. isolation) green, 2026-12-02. Uncommitted.

## Follow-on: Emacs from the cache (2026-12-02)

- `emacs/emacs.nix`: `withXwidgets = false` flag (was a forced `true`
  override). `override {withXwidgets = false;}` evaluates to the stock
  `emacs-git-pgtk` outPath (checked), so one expression covers both.
- `emacs/flake.nix`: `nixpkgs.follows = "emacs-overlay/nixpkgs"`. Evidence:
  emacs-git-pgtk 20261126.0 against the overlay's nixpkgs (e713fda5) or
  c5553051 → narinfo 200 on nix-community.cachix.org; against the root lock's
  nested pin (58d0d3e9) → 404. After the change, Sleipnir's home Emacs
  (via `--override-input emacs path:…`) → 200.
- Elisp packages are still built against this Emacs locally (not checked
  against the cache).
- Gate + coverage green after both changes.
