# ISS-032: Ghostty pastes stale clipboard: wlroots silently rejects set_selection

<!-- Backlog item body — context, detail, links. The structured, queried fields
     live in the sister `backlog-NNN.toml`; this prose is free-form and is never
     structurally parsed (the storage rule). -->

## Upstream

Reported to wlroots on 2026-12-18:
https://gitlab.freedesktop.org/wlroots/wlroots/-/work_items/4180

## Symptom

From some point on, every Ghostty window pastes the same old text (seen
2026-12-18: `this as the governing co`). `wl-paste`, noctalia's clipboard
history and kitty all show the current clipboard. A new Ghostty window
does not help, because with `gtk-single-instance = detect` it opens in
the same process (one `ghostty` process, started 12:33).

Versions: Ghostty 1.4.0, GTK 4.24.1, river 0.6.0-dev (davlee fork,
`ad1de751`, pinned in the orrery flake), wlroots 0.20.2.

## Cause

```
ghostty (GTK)                      river / wlroots 0.20.2
─────────────                      ──────────────────────
copy (copy-on-select, or OSC 52
 from a program, e.g. Claude Code)
 ├─ GTK keeps the text as "mine"
 └─ set_selection(src, serial) ──▶ serial invalid or older than the
                                    current clipboard → rejected silently.
                                    No wl_data_source.cancelled sent.
GTK still thinks it owns the
clipboard: it ignores other apps'
clipboard offers and pastes its own
cached text until the process exits.
```

## Evidence

1. **The running process is stuck; a fresh one is not.** A probe script asks
   the terminal for its clipboard with OSC 52 (the escape sequence that
   terminal programs use to read/write the clipboard; `clipboard-read =
   allow`). Clipboard at the time: `GHOSTTY WHYY`.
   - `ghostty +new-window -e probe.sh` (window in the running process) →
     `this as the governing co`
   - `ghostty --gtk-single-instance=false -e probe.sh` (fresh process) →
     `GHOSTTY WHYY`
2. **Reproduced in a fresh process with `WAYLAND_DEBUG=client`.** The probe
   wrote `PROBE-FROM-GHOSTTY` with OSC 52, then `wl-copy OTHER-FROM-WLCOPY`
   ran outside, then the probe read the clipboard back.
   - Trace: `create_data_source(wl_data_source#62)`, then
     `set_selection(wl_data_source#62, 0)`, with serial 0. The window had
     received no input yet.
   - `wl-paste` was unchanged after the write, so the compositor rejected it.
   - No `wl_data_source#62.cancelled` event followed.
   - Ghostty received `wl_data_device.selection(<new offer>)` after
     `wl-copy`, but still reported `PROBE-FROM-GHOSTTY`.
3. **wlroots code.** `types/data_device/wlr_data_device.c`,
   `wlr_seat_request_set_selection` (same in 0.20.2 and in master on
   2026-12-18) has two rejection branches, "serial was never given to
   client" and "serial indicates superseded". Both just `return`. The
   source is neither destroyed nor cancelled. river only passes the request
   through (`river/Seat.zig:1545` `handleRequestSetSelection` →
   `wlr_seat.setSelection`).
4. **kitty works.** It does not depend on the GTK behaviour that keeps the
   stale copy.

## Inference (not verified)

- GTK 4 (`gdkclipboard-wayland.c`) ignores incoming selection offers while it
  holds its own data source, and drops that source only on
  `wl_data_source.cancelled`. That matches the observed behaviour. The GTK
  source has not been read to confirm it.
- Probable trigger in daily use is the "superseded" branch: `wl-copy` and
  noctalia set the clipboard through the data-control protocol with a fresh
  display serial. A Ghostty copy then arrives before the next key press or
  click and carries an older input serial, so wlroots rejects it. Probable
  sources of that copy: OSC 52 from Claude Code, or copy-on-select.
- The user reports that `gtk-single-instance = true` makes the problem *less*
  frequent. The tests here do not explain this. A fresh process is healthy,
  and one process per window should only limit the blast radius.

## Workarounds

- Quit and restart the whole Ghostty process. zmx sessions survive.
- `gtk-single-instance = false` so that a stuck window affects only itself.

## Mitigation in place (2026-12-18)

`copy-on-select = true` (copies a mouse selection to the primary selection
only, not the clipboard) removes one trigger. OSC 52 writes, e.g. copying in
Claude Code, still go to the clipboard and can still wedge the process.
Restarting Ghostty and `gtk-single-instance = false` were rejected as
workarounds.

## Proposed fix

Patch wlroots so that a rejected request cancels the source. Before both
`return`s in `wlr_seat_request_set_selection`:

```c
if (source) wlr_data_source_destroy(source);
```

`client_data_source_destroy` already sends `wl_data_source.cancelled` and
makes the resource inert. That is the same path used when a selection is
replaced, so GTK would get the signal it waits for. Check whether
`wlr_primary_selection.c` has the same flaw.

Where to apply it: the river build in the orrery flake (`river` overrideAttrs
in `~/dev/orrery/flake.nix`; flakes takes river from there, IMP-077). Override
river's wlroots input with a patched one. Testing needs a river restart
(re-login). Worth proposing upstream as a wlroots merge request.

## Patch status (2026-12-18)

Patch in orrery: `nix/patches/wlroots-cancel-rejected-selection.patch`,
applied to river's `wlroots_0_20` in `~/dev/orrery/flake.nix` (uncommitted
at time of writing). It covers the clipboard and the primary selection. It
destroys the source only when the request came from a client (non-NULL
`client`) and the source is not already the current selection. Xwayland and
data-control call the same functions with a NULL client and keep their own
pointers to the source, so they are not touched.

Verified with the same repro in a headless nested river, with argen as WM
(`WLR_BACKENDS=headless WLR_RENDERER=gles2`):

| river   | rejected `set_selection(src, 0)` | `cancelled` sent | Ghostty reads back   |
|---------|----------------------------------|------------------|----------------------|
| stock   | yes                              | no               | `PROBE-FROM-GHOSTTY` |
| patched | yes                              | yes              | `OTHER-FROM-WLCOPY`  |

Not yet verified: the live session after re-login, and the "superseded"
branch (it shares the same helper).

## Repro script

```bash
#!/usr/bin/env bash
# probe2.sh OUT — run as: WAYLAND_DEBUG=client ghostty --gtk-single-instance=false -e probe2.sh OUT
# while it sleeps, run `wl-copy OTHER` outside; OUT then holds Ghostty's view.
out=$1
printf '\e]52;c;%s\a' "$(printf PROBE-FROM-GHOSTTY | base64)"
sleep 4
stty -echo -icanon min 0 time 30
printf '\e]52;c;?\a'
resp=$(dd bs=1 count=4096 2>/dev/null)
stty sane
printf '%s' "$resp" | sed -E 's/.*52;c;([^\a\x1b]*).*/\1/' | base64 -d > "$out"
```

## To close

With patched wlroots, repeat the repro. Expect a `wl_data_source.cancelled`
in the trace after the rejected `set_selection`, and the probe to read back
`OTHER`.
