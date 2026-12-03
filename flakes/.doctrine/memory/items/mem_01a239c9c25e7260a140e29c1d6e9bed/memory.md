Emacs master between 6fcbd85 (2026-11-14, good) and aaa70b9 (bad) made `cr_put_image_to_cr_data` keep a second Cairo surface, `img->cr_surface`, which pgtk now draws. `canvas_prepare_for_display` still updates only `img->cr_data`'s surface, so `canvas-refresh` never reaches the screen: canvases show black (the zeroed copy made at load) or stale/garbage pixels. excali-mode shows a mix of black/white/garbage tiles that scramble on resize.

Fix carried locally: `flakes/emacs/patches/canvas-refresh-cr-surface.patch`, applied via `overrideAttrs` in `flakes/emacs/emacs.nix`. It forces a source build of Emacs. Upstream report drafted (not sent): `canvas-refresh-cr-surface.bug.md`, same dir.

Remove the patch once upstream `canvas_prepare_for_display` mentions `cr_surface`. If the patch fails to apply after an emacs-overlay bump, check that first.

Separate excali-mode bug (fixed in the fork at 2615056, branch nix-flake): when the window shrank below the tile mosaic, redisplay looped forever and leaked memory, because GC doesn't run inside redisplay. Symptom: daemon at 100% CPU, RSS climbing to tens of GB, earlyoom kill.