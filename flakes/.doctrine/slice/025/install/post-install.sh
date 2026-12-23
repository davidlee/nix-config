#!/usr/bin/env bash
# SL-025 PHASE-04: after nixos-install, as root on the ISO (/mnt mounted).
# Checks the fallback loader, sets david's password, authorises an ssh key
# for david (Gungnir's sshd has password auth off).
#   scp post-install.sh nixos@<ip>: && ssh -t nixos@<ip> sudo bash post-install.sh "'$(cat ~/.ssh/id_ed25519.pub)'"
set -euo pipefail
pubkey=${1:?usage: post-install.sh "<ssh public key>"}

# Checklist 1 precondition (RV-050 F-5): the fallback loader exists.
if [ ! -f /mnt/boot/EFI/BOOT/BOOTAA64.EFI ]; then
  echo "FAIL: no EFI/BOOT/BOOTAA64.EFI" >&2
  exit 1
fi
echo "OK: EFI/BOOT/BOOTAA64.EFI present"

echo "Set david's password:"
nixos-enter --root /mnt -c 'passwd david'
install -d -m 700 /mnt/home/david/.ssh
printf '%s\n' "$pubkey" > /mnt/home/david/.ssh/authorized_keys
chmod 600 /mnt/home/david/.ssh/authorized_keys
nixos-enter --root /mnt -c 'chown -R david:users /home/david/.ssh'

echo "Done. Shut down, detach the ISO, boot (checklist 1). Then run bootstrap-home.sh."
