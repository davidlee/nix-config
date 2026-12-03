# CHR-035: Drop the Emacs canvas-refresh cr_surface patch once upstream fixes it

<!-- Backlog item body — context, detail, links. The structured, queried fields
     live in the sister `backlog-NNN.toml`; this prose is free-form and is never
     structurally parsed (the storage rule). -->

`flakes/emacs/emacs.nix` applies `patches/canvas-refresh-cr-surface.patch` to
`emacs-git-pgtk` via `overrideAttrs` (96ca0149). Without it, `canvas-refresh`
leaves the Cairo image copy (`img->cr_surface`) stale under pgtk, so canvas
images (excali-mode) render wrong. The patch forces a source build on every
emacs-overlay bump.

Caused by Emacs c9f0656d475 (Bug#79204, landed 2026-11-21); still broken on
master 2026-12-02. Not reported upstream yet (2026-12-03): Emacs takes
patches by mail (a follow-up goes to 79204@debbugs.gnu.org), and the user
expects it to be noticed and fixed soon. Watch Bug#79204 for a fix. The
draft report sits beside the patch:
`flakes/emacs/patches/canvas-refresh-cr-surface.bug.md`.

## Done when

- Emacs master has a fix for the stale `cr_surface` in `canvas-refresh`
  (check `src/image.c` history), and the locked emacs-overlay carries it.
- The patch, its `.bug.md` and the `overrideAttrs` are removed; the comment in
  `emacs.nix` goes with them.
- Verified: `excali-new` renders a white canvas, Emacs RSS stays flat while
  drawing. Test headless (sway), not with visible GUI windows.

## Notes

- If the patch stops applying on an overlay bump, the build fails loudly;
  that is the likeliest signal that upstream changed the code.
- Unverified side issue from the original investigation: `cr_surface` DPI
  scaling (`resx / 96`) at non-96 DPI. Recheck when reviewing upstream's fix.
- The workaround registry (`workarounds/`) cannot track this: it probes
  nixpkgs attrs only. See IMP-041.
