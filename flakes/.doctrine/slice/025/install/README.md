# Gungnir install on Draupnir (SL-025 PHASE-04)

Everything runs from a terminal on Draupnir, over SSH, with your agent
forwarded (`-A`): the flake's private `fleet` input (git+ssh) is fetched
whenever the flake is read, so every install and switch needs a GitHub key. Only two commands are
typed on the VM console.

1. **UTM → New VM → Virtualize → Linux, QEMU backend.** 12 GB RAM, 6 cores,
   64 GB disk, **raw** image (not qcow2), VirtIO disk, display
   `virtio-gpu-gl-pci`, shared network. Boot the NixOS minimal aarch64 ISO
   (unstable).

2. **VM console** (logged in as `nixos`):

   ```
   passwd                 # any throwaway password, for ssh
   ip -4 -br a            # note the 192.168.64.x address
   ```

   If ssh is refused below, also run `sudo systemctl start sshd`.

3. **Draupnir:**

   ```
   git -C ~ pull                       # brings these scripts
   cd ~/flakes/.doctrine/slice/025/install
   ip=192.168.64.x
   scp install-root.sh post-install.sh nixos@$ip: && ssh -A -t nixos@$ip sudo --preserve-env=SSH_AUTH_SOCK bash install-root.sh "'$(cat ~/.ssh/id_ed25519.pub)'"
   ```

   Already partitioned and installed by hand? Run only the tail:
   `scp post-install.sh nixos@$ip: && ssh -t nixos@$ip sudo bash post-install.sh "'$(cat ~/.ssh/id_ed25519.pub)'"`

   It partitions `/dev/vda`, installs, checks for `EFI/BOOT/BOOTAA64.EFI`, asks
   for david's password, and authorises your key for `david`. Slow: our own
   inputs build in the guest.

4. **VM:** shut down, remove the ISO from the drive, boot. → checklist 1.
   Then a **new** VM with the same raw disk attached also boots → checklist 2
   (copy the disk image, or reattach it; keep one of the two VMs).

5. **Draupnir.** The installed system usually keeps the ISO's address; a new
   VM gets a new one. If ssh can't reach it, log in on a tty (Ctrl-Alt-F2)
   and run `ip -4 -br a`.

   ```
   ssh -A david@$ip bash -s < bootstrap-home.sh
   ```

   Clones `$HOME` at the install revision, clones orrery at its `stable`
   commit, and runs `home-manager switch`. → checklist 3.

6. **VM:** log in at the greeter (river is preselected). The first start
   builds orrery's tools (slow). → checklist 4 and 5 (see `../notes.md`
   § Draupnir install).

`ssh-keygen -R $ip` if ssh complains the host key changed between the ISO
and the installed system.
