Extends [[mem.pattern.flakes.drv-gate]]. Seen in SL-025 (2026-12-22): ~/dev/postal took three commits during two phases, and each moved Sleipnir's home drv.

To show a diff comes from the checkout and not from the change:

```bash
C=<scratch>/headcopy; git -C ~ archive HEAD flakes | tar -x -C $C   # the pre-change tree
rev=$(git -C ~/dev/postal rev-parse HEAD)
ov="--override-input agents path:$PWD/agents --override-input emacs path:$PWD/emacs \
  $(bin/dev-checkouts override | sed "s|git+file:///home/david/dev/postal|&?rev=$rev|")"
nix eval --raw "path:$C/flakes#homeConfigurations.\"david@Sleipnir\".activationPackage.drvPath" $ov --no-write-lock-file
nix eval --raw ".#homeConfigurations.\"david@Sleipnir\".activationPackage.drvPath" $ov --no-write-lock-file
```

Equal output means the change moves nothing.

- Pin with `?rev=` on **both** sides. Two evals run back to back can still straddle a commit in a busy checkout.
- Never compare a `?rev=` eval against a `just drvs` snapshot. `?rev=` drops the checkout's dirty tracked edits, and the snapshot includes them.
- A raw `nix eval` of a **system** differs between a `path:` copy and the git tree. The only difference is `etc-nix-registry.json` (the flake's own source path). `just drvs` pins that path, a raw eval does not, so a raw system comparison is not evidence. Compare homes, or run nix-diff and check that only the registry differs.
- `nix-diff` prints "Skipping environment comparison" when inputs differ. That does not prove the package list is unchanged.