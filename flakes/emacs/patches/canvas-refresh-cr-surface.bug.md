# Draft: bug-gnu-emacs report — canvas-refresh does not reach the screen on Cairo

Status: DRAFT, not sent. Patch: `canvas-refresh-cr-surface.patch` (same dir).
Send as a follow-up to Bug#79204, the bug of the change that caused it:
mail 79204@debbugs.gnu.org (reopen it if it is closed).  Attach
`0001-Repaint-the-Cairo-surface-copy-when-a-canvas-is-refr.patch` (same
dir; `git format-patch` of branch `fix-canvas-cr-surface` in
~/.local/src/emacs).  The bare `.patch` is what emacs.nix applies.

---

Subject: 32.0.50; canvas-refresh has no visible effect on Cairo builds (img->cr_surface is never updated)

Since c9f0656d475 (Bug#79204, "Improve performance when working with
large images in Cairo"), a canvas image on Cairo builds (seen on pgtk)
shows black or stale pixels: changes to its pixel buffer followed by
`canvas-refresh` never reach the screen.

## Recipe (emacs -Q, pgtk)

```elisp
(defvar repro-data (make-vector (* 200 200) #xffff0000))      ; red
(defvar repro-spec (list 'image :type 'canvas :id 'repro
                         :data-width 200 :data-height 200 :data repro-data))
(switch-to-buffer "*canvas*")
(insert (propertize " " 'display repro-spec))
(redisplay t)
(fillarray repro-data #xff00ff00)                              ; green
(canvas-refresh repro-spec t)
(redisplay t)
```

Expected: a green square.  Actual: a black square (neither red nor green).
Checked by screenshot under a headless wlroots compositor:

| build                              | pixel inside canvas |
|------------------------------------|---------------------|
| master 2bdf5612d2 (2026-12-02)     | #000000             |
| same + attached patch              | #00FF00             |

The same happens when a dynamic module writes through `canvas_data`
and calls `canvas-refresh`.  After a window resize, freshly created
canvases show black, or whatever memory the copy happened to hold.

## Regression range

Bisected using prebuilt pgtk builds and an excali-mode resize test
(tiles of canvas images, see below):

- good: 6fcbd85db7f70488027744d8af3f1446b73ca004 (2026-11-14)
- bad:  builds from 2026-11-21 on

The only change to image.c or pgtkterm.c in that range is c9f0656d475
(committed 2026-11-21).  With it, `cr_put_image_to_cr_data` (image.c)
makes a second surface, `img->cr_surface`.  It paints the pattern once onto a new image
surface, sized by `cr_adjust_surface_size`.  `pgtk_cr_draw_image` now
draws that surface (pgtkterm.c, `pgtk_cr_draw_image (..., s->img->cr_data,
s->img->cr_surface, ...)`).

`canvas_prepare_for_display` (image.c, the `USE_CAIRO` "optimized canvas
reloading" branch) still copies the canvas pixels only into the surface of
`img->cr_data`.  `img->cr_surface` keeps whatever it held when the image was
loaded: the zeroed pixmap, so black.

## Patch

After `cairo_surface_mark_dirty`, repaint `img->cr_surface` from the updated
pattern with `CAIRO_OPERATOR_SOURCE`.  With the patch, both the recipe above
and the module case render correctly.

## Possibly related (not verified)

The same commit makes `x_cr_draw_image` (xterm.c) draw `img->cr_surface`,
and on a Cairo build `canvas_prepare_for_display` takes the `USE_CAIRO`
branch before the X11 one.  So X11 Cairo builds probably show the same
bug.  I have only tested pgtk.

`cr_adjust_surface_size` scales the copy by resx/96 and resy/96, but the
pattern is painted at 1:1.  At a DPI other than 96 this would leave part of
every image's copy unpainted.  This applies to all images, not only canvases.
I have only tested at 96 DPI.

## Context

Found through excali-mode (an Excalidraw editor built on canvas images and a
module).  It shows the window as a grid of canvas tiles and refreshes only the
tiles that changed, so you see a mix of black, white and garbage tiles.  The
grid scrambles as the window is resized.

---

## Notes (not for the report)

- Evidence: headless sway (`WLR_BACKENDS=headless`, pixman renderer) + grim.
  Session scripts lived in the Claude scratchpad (`hl/run.sh`, `minimal.el`,
  `resize.el`); the recipe above is the self-contained part.
- Builds checked with the resize test: 11-07 and 11-14 good; 11-21, 11-25,
  11-26 and 12-02 bad; 12-02 + patch good.
- Before sending: check whether master already fixed this, by grepping
  `canvas_prepare_for_display` for `cr_surface`.
- 2026-12-03: still broken on master adf3827dd6c (2026-12-02).
  `cr_surface` is only created and freed in image.c; the patch applies
  cleanly.  No later commit touches image.c/pgtkterm.c or mentions canvas.
  Culprit found by `git log` in ~/.local/src/emacs, not by bisect build.
