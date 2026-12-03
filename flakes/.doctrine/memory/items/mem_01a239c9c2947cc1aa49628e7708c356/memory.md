The user objected strongly ("incredibly annoying") to repeated `emacs -Q` test frames appearing on their desktop during debugging. For any GUI or redisplay test:

- Isolated runtime: `XDG_RUNTIME_DIR=$(mktemp -d)`, `WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1`, and unset `WAYLAND_DISPLAY`, `DISPLAY` and `SWAYSOCK`.
- Start `nix shell nixpkgs#sway nixpkgs#grim -c sway -c <conf>`, with `output HEADLESS-1 resolution WxH` in the conf.
- Wait for `$XDG_RUNTIME_DIR/wayland-*`, export `WAYLAND_DISPLAY` to that socket, then run emacs with a `-l` script that calls `grim` (optionally `-g "x,y WxH"`) and `kill-emacs`.
- Analyse the screenshots with imagemagick (`magick ... txt:-`, `-format '%[fx:1-mean]'`).

Results are deterministic; it bisected an Emacs canvas regression across store builds. Live-daemon introspection also stays off-screen: `emacsclient --eval` (with `ALTERNATE_EDITOR=false`), or gdb if `kernel.yama.ptrace_scope=0`. The default is 1; ask the user to change it. To read a buffer-local inside a stuck redisplay: gdb, break `try_window`, `Feval` a read form, `debug_print`. Output goes to `journalctl --user -u emacs`.