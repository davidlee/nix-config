# SPEC-003: Dev-environment contract

<!-- Reference forms: `lib:reference/glossary.md` § reference forms. -->

## Overview

How a project on this host gets its development environment: a shell, jailed
agents and quotient forms, built around the project's own tools. The project
states what it needs and knows nothing about agents, beyond the harness of a jail
it declares for itself (DEC-131). The personal layer decides how to work and
knows nothing about the project.

Four layers. Each fact has one owner (DEC-108), and each arrow points from a
reader to what it reads.

```mermaid
flowchart LR
  P["project flake<br/>dev-tools + passthru.devEnv"]
  C["consumer<br/>dev-envs"]
  L["jail library<br/>agents/jailed-agents.nix"]
  H["host facts<br/>agents/doctrine.nix · dev-env.nix · gateway.nix"]
  R["root flake<br/>NixOS env · home-manager"]
  C -- "dev-tools, devEnv" --> P
  C -- "makers, posture" --> L
  L --> H
  C --> H
  R --> H
```

| layer | owns | test for a new item |
|---|---|---|
| host facts | Doctrine's directories, the env list, the gateway's address | true of this host, whatever the project |
| jail library | posture, makers, combinators; applies host facts | true of every jail anyone builds here |
| consumer | the jail set, unjailed CLIs, shorthands, forms, pinned builds | a preference for working on any project |
| project | its tools, what they need, and any jail of its own | true of the project, whoever works on it |

This spec is the contract between the layers. The jail library's internals are
out of scope (CHR-020); `agents/README.md` is their reference.

## Producer contract

A project joins by exporting one derivation (`dev-envs/flake.nix`, `devTools`):

```nix
packages.<system>.dev-tools = pkgs.buildEnv {
  name = "…-dev-tools";
  paths = […];                       # every tool the project's gate needs
  passthru.devEnv = {                # optional
    env.NAME = "value";              # set as given
    hostEnv = ["OTHER"];             # forwarded from the launch environment when set
    outerGitDir = ".cfg";            # a repository above the project, read-only
    mounts = [ { from; to; mode; } ]; # binds into each of the five jails
    jails.<name> = {…};              # a jail of the project's own (§ Declared jails)
  };
};
```

`dev-tools` carries no Doctrine: dev-envs builds its shell, jails and forms from
it, and a jail's `extraPkgs` precede the host install on PATH, so a Nix Doctrine
there would shadow it. A room has no host binary, so a fleet repo that uses
Doctrine also exports `capsule-tools`, by default `dev-tools` plus Doctrine, and its
fleet target sets `toolsPackage = "capsule-tools"` (DEC-130). The fleet target
changes before Doctrine leaves `dev-tools` (DEC-112's order). `dev-envs` does not
read `capsule-tools`.

The project may rely on:

- Its tools are built at its own `flake.lock`. The consumer takes the project as
  source (`flake = false`) and evaluates it with flake-compat, because an
  overridden flake input is relocked under the consumer (Lix 2.95.4).
  `checks.project-pins` tests this mechanism with the stub project; it does not
  inspect a real project.
- `env` reaches every jail, every form and the shell. `hostEnv` names reach
  every jail and form, and only when set at launch; the shell inherits them from
  the caller's environment anyway.
- Only tracked files reach the consumer: the project input is `git+file`. The
  exception is a project named with `--project path:…`, where the git toplevel
  is not the project: all of its directory reaches the store.
- `outerGitDir` names a git dir beside the launch directory, whose worktree is
  the launch directory's parent (the home repo: `~/.cfg`, worktree `$HOME`). A
  jail or form launched from the project root sees that repository read-only:
  `status`, `log` and `diff` work, nothing can be staged or committed, and every
  tracked path outside the project reads as deleted. Remotes and branch tracking
  are absent. A launch from a subdirectory finds no repository.
- `mounts` bind into each of the five jails, after the persisted home, so a
  mount under `~` shows through it. A mount reads as in § Declared jails. Forms,
  the shell and declared jails do not get them.

The project owes nothing else. It names none of dev-envs' jails, agents, forms
or gateway. It may declare jails of its own, in a closed vocabulary that
dev-envs interprets (§ Declared jails). `_templates/dev-env` is the contract as a
working flake.

### `devEnv` schema and refusals

`checkDevEnv` (`dev-envs/dev-env.nix`) evaluates `devEnv` and throws once, naming
`packages.<system>.dev-tools.passthru.devEnv` and listing every error.

| input | result |
|---|---|
| no `devEnv` | `{env = {}; hostEnv = []; mounts = []; jails = {};}` |
| not an attrset | refused |
| a key other than `env`, `hostEnv`, `outerGitDir`, `mounts`, `jails` | refused |
| `env` not an attrset, or a value not a string | refused |
| `hostEnv` not a list of strings | refused |
| `outerGitDir` not a bare directory name | refused |
| a name that is not a valid POSIX name | refused |
| a name in `env` or `hostEnv` also in the host's env list | refused: one owner per fact |
| `jails` not an attrset | refused |
| a jail name not matching `[A-Za-z0-9][A-Za-z0-9._-]*`, or a built-in jail's (`pi`, `pi-research`, `claude`, `codex`, `shell`) | refused: it would shadow `jailed-<name>` |
| a declaration, mount or forward not an attrset, or with a key outside its vocabulary | refused |
| `agent` absent or not a harness dev-envs maps (`pi`) | refused |
| `network` absent or not `"offline"` | refused |
| `mounts` or `forwards` not a list | refused |
| a mount's `from` empty, absolute, climbing (`..`), or `$…` not `$VAR` / `$VAR/path` | refused |
| a mount's `to` not absolute, `~` or `~/path`, or climbing | refused |
| a mount's `mode` not `ro` or `rw` | refused |
| a forward's `port` not an integer in 1–65535, or its `socket` not an absolute, non-climbing path | refused |

The host's env list here means `hostDevEnv.env` and `hostOnlyEnv`: `hostNames`
(`dev-envs/dev-env.nix`) takes both. Each jail refusal names its field
(`jails.<name>.mounts[i].from`); `jailErrors` holds them. The mount rows apply
to the project's `mounts` too, named `mounts[i].from`; `fieldErrors` holds the
checks both share. `mounts` and `forwards` default to `[]`.

## Host facts

Plain data under `agents/`, read by relative path. Nothing copies them.

| fact | owner | readers |
|---|---|---|
| Doctrine's install dir, `.local/share/doctrine/bin` (home-relative) | `agents/doctrine.nix` `installBinDir` | `modules/user-bin-path.nix`, jail library |
| Where a jail sees a Nix-built Doctrine, `/run/doctrine-nix-bin` | `agents/doctrine.nix` `nixBinDir` | jail library |
| The env list and its packages | `agents/dev-env.nix` `for pkgs` → `env`, `packages` | `dev.env` feature, consumer through `hostDevEnv` |
| The host shell's sccache socket | `agents/dev-env.nix` `for pkgs` → `hostOnlyEnv` (Linux) | `dev.env` feature applies it; `checkDevEnv` reads its names |
| The gateway's address and client keys | `agents/gateway.nix` | jail library; SPEC-001 owns the contract |
| Order of user bin directories | `modules/user-bin-path.nix` | pam (Linux), `home.sessionPath` (darwin) |

A variable and the package that makes it work are one fact: whoever applies
`RUSTC_WRAPPER=sccache` also applies sccache. `mold` and its flag are Linux only.

`for` returns `{env; hostOnlyEnv; packages;}`. `env` goes everywhere: host shells,
jails, forms, the consumer's shell. `hostOnlyEnv` goes to host shells and never
to a jail or form.

## What each surface gets

`dev-envs#default` and the forms are built from the same four values: the
project's `dev-tools`, `hostDevEnv`, the validated `devEnv` and `dev-db`. The
consumer is Linux only and holds no keys of its own.

| | jail | form | shell |
|---|---|---|---|
| project's `dev-tools` | yes | yes | yes |
| host list and its packages | yes | yes | yes |
| `dev-db`, a project's throwaway Postgres | yes | yes | yes |
| `quotient-hostile-audit`, the write-denial probe over the linked forms | no | no | yes |
| `devEnv.env` | yes | yes | yes |
| `devEnv.hostEnv` | forwarded | forwarded | inherited |
| `devEnv.outerGitDir` | read-only, at `/workspace` | read-only, at `$HOME` | no: the host's own git |
| `devEnv.mounts` | yes | no | no: the host's own paths |
| posture (`posture` in the library) | yes | yes | none |
| host Doctrine on PATH | yes | yes | from the host PATH |
| Nix Doctrine at `/run/doctrine-nix-bin`, off PATH | yes | yes | no |
| own sccache socket `/tmp/sccache.sock` | yes | yes | no: the host's, from `dev.env` |
| sound: host pulse at `/run/host-pulse`, the `Stop` hook's file | yes | no | the host's |
| zmx `state` on the launching host session: `zmx-state`, relayed over `/run/zmx-state`, no zmx socket | yes | no | the host's |
| postal launch: the launch's directory at `/run/postal`, read-only; `POSTAL_SOCKET`, `POSTAL_RUN` | yes, for Claude, Codex and pi | no | no |
| gateway key | yes, key `pi` | yes, key `pi` | no |

The jail column is the five built-in jails. A declared jail differs as
§ Declared jails says.

`dev-db` (`dev-envs/dev-db.sh`) runs the Postgres in the project's `dev-tools`
on a unix socket under `/tmp/$DEV_DB_NAME/db`. The consumer carries the command
and the project carries the server, so `dev-db` works for a project whose tools
include `postgresql`. Nothing listens on TCP: jails share host loopback, where a
port would collide and trust auth would be open to every jail (RSK-001). In a
jail or form `/tmp` is private, so each has its own cluster. In the shell `/tmp`
is the host's, and the cluster outlives the session.

### The jail set

| jail | agent | profile | subagents | shorthand |
|---|---|---|---|---|
| `jailed-pi` | pi | `specDev` | itself, depth 2 | `jpi` |
| `jailed-pi-research` | pi | `research` | itself | — |
| `jailed-claude` | claude | `specDev` | itself, pi; depth 2 | `jcl` (adds `--dangerously-skip-permissions`) |
| `jailed-codex` | codex | `specDev` | claude, pi, codex | `jcx` |
| `jailed-shell` | zsh | `specDev` | pi, claude | `jsh` |

These five are the same for every project; a project may add its own
(§ Declared jails). Profiles are defined in
`agents/README.md` § Profiles. A jail's home is a persisted directory bound over
the host's `$HOME` path, so `~` is the same string on both sides and different
files. The project is bound read-write at `/workspace/<name>`.

A jail delegates through its subagents. `jailed-claude`, `jailed-codex` and
`jailed-shell` also carry the real quotient, declared by `quotientServer`
(DEC-123): it is on their PATH, claude and codex have it registered as an MCP
server, and its delegates run in the project's forms, nested in the jail.
`jailed-pi` and `jailed-pi-research` do not: `quotient` is not on their PATH, so
a project's `.mcp.json` entry for it has no server there.

That server runs under the jail's own read-only policy, not the host's. Its root
is `/workspace`, so the jail's mounts are its limit, and it names its forms, so
nothing needs `quotient allow` in a jail. Profiles are the host's directory,
bound read-only (DEC-126). Its protection binds delegates, not the agent.
`agents/README.md` § In-jail quotient has the mechanics.

No jail in the set carries the quotient relay (DEC-122). The relay is a
capability for a jail declared for cross-repo delegation (IDE-010), and it is
not a `passthru.devEnv` key.

### Declared jails

A project declares a jail as data, and dev-envs builds it as `jailed-<name>` on
the shell's PATH and as a flake package (DEC-131, after nemesis:DEC-235). The
vocabulary is closed; `dev-envs/dev-env.nix` validates and interprets it:

```nix
jails.<name> = {
  agent = "pi";                                  # a harness dev-envs maps to a maker
  network = "offline";                           # the only one: the gateway and the forwards
  mounts = [ { from; to; mode; } ];              # binds into an otherwise empty jail
  forwards = [ { port; socket; } ];              # in-jail 127.0.0.1:port -> a jail socket
};
```

A declared jail starts empty, unlike the five:

- No launch directory: the project is not at `/workspace`, and `outerGitDir`
  does not apply. What it sees of the project is what it mounts.
- An ephemeral home (`ephemeralHome`): `~` is a tmpfs, discarded on exit.
- None of the host's integrations (`hostIntegrations = false`,
  nemesis:DEC-237): no `JAIL_WORKSPACE_DEPS` binds, Malebolge bridge, host git
  excludes or zmx state relay. dev-envs gives it no sound and no project
  `mounts` either.
- No Doctrine, quotient, subagents or git identity.
- pi runs as `pi --no-builtin-tools`, so its tools are its MCP servers'
  alone (nemesis:DEC-236).

It holds the gateway in socket mode (key `pi`), the project's tools and env, the
host env list, its mounts and one in-jail forwarder per forward.

A mount's `from` is relative to the launch directory, or `$VAR` / `$VAR/path`,
expanded when the jail starts; `to` is an absolute jail path, `~` being the
jail's home. `mountArgs` quotes every literal part, so each side stays one shell
word. A forward is the agents library's `forwarderEntry`: a socat inside the
jail listening on `port`, relaying to `socket`, which a mount must provide.

The agents library's options (`ephemeralHome`, `hostIntegrations`,
`forwarderEntry`) are its own contract (CHR-020); `agents/README.md` documents
them.

### Doctrine on both sides

The host's install dir is bound read-only at its own path, with its binary's
store closure, and goes on PATH. So one path names Doctrine on both sides, and
what `doctrine install` bakes (`BIN_PATH` in the pi extension, `command` in
codex's config) is valid on both. If Doctrine is not installed, the bind is
skipped and the jail has no `doctrine`. It is the only `doctrine` on PATH because
`dev-tools` carries none.

The Nix Doctrine is a pinned reference build, the consumer's `doctrine` input. It
is mounted but not on PATH: a tool must name it.

### The shell

`use_dev_envs` (`envrc/dev-envs.sh`) enters `dev-envs#default` with the checkout's
toplevel as `project` and the in-tree `agents` library, read-only:

```zsh
source_env_if_exists ~/flakes/envrc/dev-envs.sh
use_dev_envs || use flake .
```

It carries the five jails and any declared ones, the unjailed `pi`, `claude`
and `codex`, the shorthands, the tools and the env. Doctrine's pin in dev-envs' lock is
deliberately not overridden.

### Forms

`quotient-read` and `quotient-write` are what a delegate runs in. `bin/dev-envs-forms`
builds them and links `.quotient/forms/{read,write}`; `.quotient/result-*` are
the GC roots. On the host, approval is the operator's act: `quotient allow`, again
after every form rebuild. With no approval and no link, quotient runs the machine forms. A
link nobody approved, or a rebuilt form under an old approval, is refused
`form-unapproved`; an approved root whose link is gone is refused `form-invalid`,
with no fallback (`quotient help policy` § Project forms).

A form's `~/.cargo` and sccache cache were not present between two observed runs:
treat them as per-run (IMP-059). `cargo --offline` fails in a form.

## Degrade and refuse

An absent layer gives less. A broken layer fails loudly, naming the site (DEC-105).

| condition | outcome | caught by |
|---|---|---|
| non-Linux host, or no git checkout | `use_dev_envs` returns 1; the `.envrc`'s `\|\|` takes the project's own shell | `envrc/dev-envs-test` |
| no helper file | `use_dev_envs` is undefined, so the call fails and the `\|\|` takes the same path | not tested |
| no `devEnv` | host list only | `checkDevEnv` |
| no installed Doctrine | no `doctrine` in the jail | runtime `-try` bind |
| no `dev-tools` | evaluation error naming the producer contract | `dev-envs/flake.nix` |
| `dev-tools` holds `bin/doctrine` | the shell starts, with a warning naming DEC-128 | `checks.dev-env` |
| malformed `devEnv`, a `jails` declaration included | evaluation error listing each problem, naming its field | `checks.dev-env` |
| a declared mount's `$VAR` unset at launch | the jail refuses to start: `VAR: unbound variable` | observed once (IMP-074, nemesis:ASM-005), not tested |
| a form's line cannot be resolved without running it | build failure | `checks.quotient-forms` |
| the pinned `doctrine` input fails to build | every jail and form fails to build | at the lock bump; roll the pin back |
| `postal-launch` present, outside zmx | no messaging, silent: it declines at step 1 | `checks.postal-launch` |
| `postal-launch` missing, inside zmx or not | one warning, no messaging; the jail starts | `checks.postal-launch` |
| `postal-launch` failing | its own line, no messaging; the jail starts | `checks.postal-launch` |
| an incomplete result from `postal-launch`, or a missing launch directory | one warning, no messaging; the jail starts | `checks.postal-launch` |

## Responsibilities

- Own each environment fact in one layer
- Define what a project exports to join
- Validate a project's stated env before anything is built
- Give every jail, form and shell the same tools and env
- Build a project's declared jails with nothing it did not declare
- Keep one Doctrine path valid on host and in a jail
- Keep the host's sccache server out of reach of jails

## Mechanism

```
project checkout
  └─ git+file ──> dev-envs (project: flake = false)
                    flake-compat ─> dev-tools ─> devEnv ─> checkDevEnv
                    agents.lib.mkJailedAgents ─> hostDevEnv, makers, posture
                    env = hostDevEnv.env // devEnv.env
                        ├─ jails ─────────────────────────┬─> devShells.default, packages
                        ├─ devEnv.jails ─> declaredJail ──┘   (jailed-<name>)
                        └─ quotientFormFamily ─> quotient-{read,write}
```

Both entry points, `use_dev_envs` and `bin/dev-envs-forms`, pass
`--override-input project`, `--override-input agents path:~/flakes/agents` and
`--no-write-lock-file`, so a library edit lands without a push and neither
override reaches dev-envs' lock (DEC-120). `dev-envs/stub-project` is the lock's
stand-in for `project`; its lock pins a nixpkgs that dev-envs does not.

What the checks can detect:

- `checks.dev-env` runs each refusal against the real `hostDevEnv`, so a name the
  host layers own is refused from the list that sets it. Each jail refusal is run
  and must name its field. Mount words are `eval`'d as a launcher would, and must
  give exactly three words, a `$VAR` value with a space included.
- `checks.stub` finds, in each jail's launcher or the one launcher it execs, the
  bundle's path, a project `env` name and a `hostEnv` forwarding test. It covers
  the stub's declared jail too. It does not run a launcher, and it does not cover
  forms.
- `checks.declared-jail` reads the stub's `jailed-probe` launcher: no network,
  the gateway socket's bind, each declared bind, pi's `--no-builtin-tools`, and
  two forwarders in its entry chain (the gateway, and the declared forward). It
  refutes `/workspace`, a persisted home, Malebolge, git excludes, the zmx relay,
  Doctrine, quotient, a git identity and Postgres. It does not run the launcher.
- `checks.project-pins` compares the stub's `passthru.nixpkgsRev` with the stub's
  lock, so it shows the consumer keeps a project's lock for one input. `just test`
  runs it against the stub only: no other project carries that attribute, so the
  check does not apply to one, and the contract does not ask for it.
- `checks.quotient-forms` is the only static guard on the forms' bwrap line.
- `jailed-agents-test` greps launchers for the Doctrine binds and the sccache
  socket; it shows the flag is present, not that a server is reached. That `/tmp`
  is private to a jail comes from jail.nix: observed live, not tested here.

Behaviour was verified live once, at SL-023 PHASE-07 (`.doctrine/slice/023/notes.md`
§ PHASE-07 VA-1): a gate run in a jail, sccache hits in a jail and a form, and
codex reaching Doctrine's MCP server on both sides. The operator confirmed pi and
codex on both sides (PHASE-07 VH-1). No test repeats any of this.

A declared jail was run live once, at IMP-074: the real `jailed-probe --version`,
with its mounts present, bound every mount, and both forwarders reached
readiness. No test repeats it.

## Concerns

- **Shared loopback.** Networked jails share the host's network namespace, so a
  service on host `127.0.0.1` is reachable from them. sccache's server runs the
  compiler, so a shared server would run a jail's build scripts on the host.
  DEC-121 gives each side a unix socket; RSK-001 covers the class, which that does
  not close.
- **Doctrine's dispatch jail is not the library's.** `doctrine:scripts/spawn-confined.sh`
  and `pi-respawn-nofork.sh` confine with `--ro-bind / /` and inherit the env, so
  the host's socket is visible and its address arrives with the env. They set
  `SCCACHE_SERVER_UDS=/tmp/sccache.sock` themselves (RV-047 F-1). The host's address
  is safe only where a jail sets its own, so a new whole-root jail must do the same.
- **A form rebuild needs approval.** Any toolchain change gives a new form
  identity, and the host's quotient refuses delegates until `quotient allow` runs.
- **Doctrine's version skew.** The host install and the Nix Doctrine are separate
  builds; only the host install is on PATH, so a stale install is what agents run.

## Hypotheses

- The five built-in jails are the same for every project, and what a project
  needs beyond them fits the declared-jail vocabulary (DEC-131). nemesis's probe
  is the one declared jail so far. A need outside it, such as a network or
  another harness, would be a contract change needing a decision here.
- A project's tools can be described by one `buildEnv` and a flat env. Smut and
  Doctrine are the two producers tested.

## Decisions

The decisions this spec composes. Read one with `doctrine show DEC-NNN`.

| area | decisions |
|---|---|
| layers, spec | DEC-108, DEC-118 |
| producer, env | DEC-114, DEC-105 |
| consumer, forms | DEC-113, DEC-115, DEC-120 |
| Doctrine paths, PATH | DEC-107, DEC-109, DEC-110, DEC-111, DEC-112, DEC-128, DEC-130 |
| the Mac | DEC-116 |
| sccache | DEC-121 |
| delegation from a jail | DEC-122, DEC-123, DEC-124, DEC-125, DEC-126, DEC-127 |
| declared jails | DEC-131 (adopts nemesis:DEC-235, DEC-236, DEC-237) |

## Open questions

- Should `checkDevEnv` also refuse names the library sets, such as
  `CLAUDE_CODE_SHELL`? A project's `env` comes later on the bwrap line, so it
  would win (inferred from the order, not run).
- What replaces shared loopback for networked jails (RSK-001)?
- Should write forms keep a cargo home and sccache cache across runs (IMP-059)?
