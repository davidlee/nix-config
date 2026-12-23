#!/usr/bin/env bash
# SL-025 PHASE-04: install Gungnir from the NixOS minimal ISO, as root.
# Run from Draupnir (see README in this directory):
#   scp install-root.sh post-install.sh nixos@<ip>: && ssh -t nixos@<ip> sudo bash install-root.sh "'$(cat ~/.ssh/id_ed25519.pub)'"
# Wipes /dev/vda. Prompts once: david's password.
set -euo pipefail

rev=3b62253a51e745b322dbe3f364dd97ca9951743f
disk=/dev/vda
pubkey=${1:?usage: install-root.sh "<ssh public key>"}

[ -b "$disk" ] || { echo "no $disk: is the VM disk VirtIO?" >&2; exit 1; }
if blkid "$disk"* >/dev/null 2>&1; then
  read -r -p "$disk has signatures (partitions/filesystems). Wipe it? [y/N] " ok
  [ "$ok" = y ] || exit 1
  wipefs -a "$disk"
fi

# GPT; 1 GiB ESP labelled boot; the rest ext4 labelled nixos (design § Machine)
parted -s "$disk" -- mklabel gpt \
  mkpart ESP fat32 1MiB 1GiB set 1 esp on \
  mkpart nixos ext4 1GiB 100%
udevadm settle
mkfs.vfat -n boot "${disk}1"
mkfs.ext4 -F -L nixos "${disk}2"
udevadm settle

mount /dev/disk/by-label/nixos /mnt
mkdir -p /mnt/boot
mount -o umask=077 /dev/disk/by-label/boot /mnt/boot

nixos-install --no-root-passwd \
  --flake "github:davidlee/nix-config/$rev?dir=flakes#Gungnir"

bash "$(dirname "$0")/post-install.sh" "$pubkey"
