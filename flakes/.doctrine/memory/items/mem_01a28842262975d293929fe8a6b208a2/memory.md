An `add-runtime` snippet (jail.nix combinator) is spliced into the jail's
launcher, a `writeShellApplication`, whose build runs shellcheck. Any warning
fails the build of every jail that carries the snippet.

Seen (postal SL-004 PHASE-05, `agents/postal-launch.nix`): `a= b= c=` on one
line fails with SC1007. Write `a='' b='' c=''`; inside a Nix `''…''` string
that is `a=''' b=''' c='''`.

Check a new snippet by building one jail that carries it, not only its test.
