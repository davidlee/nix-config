#!/usr/bin/env bash
# SL-025 PHASE-04: bootstrap $HOME and orrery on the installed Gungnir, as david.
# Run from Draupnir (see README in this directory):
#   ssh -A david@<ip> bash -s < bootstrap-home.sh
# Non-interactive. Safe to re-run: each step skips what is already there.
# -A: the flake's private input `fleet` (git+ssh) is fetched when the flake
# is read (seen in `nix flake metadata`, nixos-install's first step), even
# though Gungnir selects nothing that uses it. The agent needs a GitHub key.
set -euo pipefail
export GIT_SSH_COMMAND="ssh -o StrictHostKeyChecking=accept-new"
ssh-add -l >/dev/null || { echo "no forwarded ssh agent: use ssh -A" >&2; exit 1; }

rev=48d8638d2c2a0279d0a78183488a7dd4b5cd66fe
orrery_rev=c8c9efb6bcd836fe4cfd992dbe05a44b28633e85
cd "$HOME"

# $HOME as the dotfiles worktree (README § Dotfiles, over https, reset to $rev
# so the river init matches the evaluated flake).
if [ ! -d "$HOME/.cfg" ]; then
  git clone --no-checkout --separate-git-dir="$HOME/.cfg" \
    https://github.com/davidlee/nix-config.git "$HOME/.cfg-tmp"
  mv "$HOME/.cfg-tmp/.git" "$HOME/.git" && rmdir "$HOME/.cfg-tmp"
  git config core.worktree "$HOME"
  git config status.showUntrackedFiles no
  git reset -q "$rev"
  git restore -- .
fi

# orrery's stable worktree at the preflighted revision (V9); the river init
# builds the WM's tools from it at first start.
if [ ! -d "$HOME/dev/orrery" ]; then
  git clone https://github.com/davidlee/orrery.git "$HOME/dev/orrery"
fi
if [ ! -e "$HOME/dev/orrery/.worktrees/stable" ]; then
  git -C "$HOME/dev/orrery" worktree add .worktrees/stable "$orrery_rev"
fi

# Checklist 3 (RV-050 F-3): the home, from the same revision as the system.
home-manager switch -b hm-backup \
  --flake "github:davidlee/nix-config/$rev?dir=flakes#david@Gungnir"
echo "OK: home activated. Log in at the greeter (river is preselected)."
