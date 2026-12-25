# agents

Exported flake which external code may depend on. Try to keep this stable, eh?
(Formerly `flakes/pub`, which remains as a re-exporting alias.)

## jailed-agents

Sandboxed LLM coding agents using [jail.nix](https://alexdav.id/projects/jail-nix/)
(bubblewrap). Linux only.

### What it provides

- `makeJailedPi`, `makeJailedCrush`, `makeJailedOpencode`, `makeJailedClaude`,
  `makeJailedCodex`, `makeJailedGemini`, `makeJailedEca`, `makeJailedZerostack`,
  `makeJailedDirge`, `makeJailedZsh` — pre-configured makers, one per
  `agentsByName` entry plus zsh
- `makeJailedAgent` — generic maker for custom agents
- `combinators` — re-exported jail.nix combinators for use in `extraOptions`
- `gatewayClient`, `gatewaySocketOptions` — a jail's `gateway` value for this
  repo's gateway, and its socket-mode options for `extraOptions` (see
  [Gateway mode](#gateway-mode-gateway))
- `forwarderEntry` — `forwarderEntry { socket; port; }`: socket mode's in-jail
  half alone (`socket-forwarder.nix`), for a socket the caller binds in itself.
  dev-envs uses it for a declared jail's forwards (nemesis:SL-026)
- `quotientFormFamily` — quotient's per-call forms for a gateway client (see
  [quotient forms](#quotient-forms))
- `posture` — the confinement every jail and every form gets, as a function of
  a combinator set (see [quotient forms](#quotient-forms))
- `outerGit` — `outerGit c {gitDir; parent;}`: a repository above the project,
  read-only, in a jail or form (`outer-git.nix`; SPEC-003's `outerGitDir`).
- `tryFwdEnv` — `tryFwdEnv c "NAME"`: forward a host variable if set, in a jail
  or a form (see [quotient forms](#quotient-forms))
- `mkJailScanCheck`, `opUnjailed` — flake checks that no jail reaches a path
  (see [Jail scan](#jail-scan))
- `satanMcpOptions` — a satan-mcp client, for `extraOptions`: the socket's
  directory `/run/user/1000/satan/mcp` read-only (never the socket file, whose
  inode satan-mcp replaces on restart), plus `XDG_RUNTIME_DIR` and
  `SATAN_MCP_SOCKET`
- `unjailed` — name→package map of the **bare** (un-jailed) agents, resolved
  from the same eval as the jails. Use it to put agents on the host devShell
  PATH (`with agents.unjailed; [ pi dirge ]`). Same drvs the jails bundle, so no extra rebuild.

Agent packages come from
[llm-agents.nix](https://github.com/numtide/llm-agents.nix), pinned **once, in
this flake** — every consumer (and the host) shares that pin. A caller may pass
its own `llm-agents` to `mkJailedAgents` / `agentsOverlay` to diverge. One exception:
[`zerostack`](https://github.com/gi-dellav/zerostack) is built in-tree
(`./zerostack.nix`, `rustPlatform.buildRustPackage`) because it is not yet in
`llm-agents.nix`. The derivation is also exported as `packages.zerostack`.
Evaluation stays lazy — clients that don't call `makeJailedZerostack` never
import the file or fetch the source.

### Sandbox defaults

Every jail gets these **base** options regardless of profile. Those marked
*posture* are also every quotient form's ([quotient forms](#quotient-forms)):

- **Workspace mount** at `/workspace/<project>/` — host cwd bind-mounted rw,
  after any workspace deps, and the jail starts there. `mountLaunchDir = false` binds nothing and starts
  in `$HOME`, the persisted home.
- **Timezone**, `no-new-session` (*posture*), terminfo (launcher only: a form is
  headless and sets `TERM=dumb`).
- **Common CLI tools**: git, ripgrep, fd, jq, curl, coreutils, etc. (*posture*;
  git is the guarded one unless `guardGit = false`). Also *posture*: the ssh
  push block, the sandboxed git identity, `CLAUDE_CODE_SHELL` and
  `UV_CACHE_DIR`.
- **Host git excludes** (*posture*), read-only. The launcher resolves the host user's
  global excludes file as git does (`core.excludesFile`, else
  `$XDG_CONFIG_HOME/git/ignore`) and mounts it at `~/.config/git/ignore` in
  the jail — git's default excludes path, so no jail gitconfig is touched.
  Agents therefore don't stage what you ignore. Skipped if the file is absent;
  overridden if the jail's own `~/.gitconfig` sets `core.excludesFile`.
- **Host doctrine** (`hostDoctrine`, default on; *posture*), read-only. doctrine's own
  cargo install root, `~/.local/share/doctrine/bin`, holds only doctrine; that
  directory is bound at its own host path, which goes on `PATH`. The jail's
  `$HOME` is the host's, so the paths `doctrine install` bakes into agent
  configs hold on both sides. The bind is a runtime argument: a static one
  under `~` would be hidden by the persisted home. A directory,
  not the file: `cargo install` renames a new file over the old one, and a file
  bind would stay on the deleted one (IMP-249), whereas a directory bind shows
  a reinstall at once. The jail sees only its own closure, so the launcher also
  binds the store paths the binary links against (its interpreter and RUNPATH,
  with their closure), as found at launch: a reinstall built by another
  toolchain needs a relaunch. One binary serves host and jail, so a project
  flake needs no `doctrine` input. If the binary is absent, the jail launches
  without it. Install with `cargo install --path . --root ~/.local/share/doctrine`.

Host audio is intentionally not part of the portable defaults. Opt in from a
machine-specific composition root with jail.nix's `$XDG_RUNTIME_DIR`-aware
`pulse` combinator, plus any host sound file the agent needs:

```nix
audioOptions = with agents.combinators; [
  pulse
  (try-readonly "/path/on/this/host/notification.wav")
];

(agents.makeJailedClaude {
  extraOptions = audioOptions;
})
```

### Profiles

Profiles control persistence, networking, and git policy. Pass `profile` to
any maker (default: `"specDev"`).

| Profile | Home | Network | SSH push | Git identity | Git guard |
|---|---|---|---|---|---|
| `specDev` | `agent` (shared, persistent) | yes | blocked | sandboxed (generic) | on |
| `research` | `agent-research` (separate) | yes | blocked | host | on |
| `offline` | `agent-offline` (separate) | no | blocked | host | on |

`Network` is fixed by the profile: no option overrides it. A gateway jail on
`offline` reaches the gateway in [socket mode](#socket-mode).
`persistedHome = "<name>"` replaces the `Home` column for one jail, so a
caller can keep a jail's state apart from the shared homes. The name is
spliced into a path and the launcher, so it must match
`[A-Za-z0-9][A-Za-z0-9._-]*`; anything else fails evaluation.

Override boolean defaults per-call with `blockSshGitPush` /
`sandboxGitIdentity` / `guardGit`. The SSH guard sets `GIT_SSH_COMMAND` to a
failing helper and clears SSH helpers. It does **not** block HTTPS pushes in networked
profiles, and is a guardrail rather than a security boundary.

The reusable sandbox identity defaults to `Jailed agent
<jailed-agent@localhost>`. Override all four fields when constructing the
library if a composition root wants a host-specific identity:

```nix
agents = inputs.agents.lib.${system}.mkJailedAgents {
  gitIdentity = {
    authorName = "Project agent";
    authorEmail = "agent@example.test";
    committerName = "Project agent";
    committerEmail = "agent@example.test";
  };
};
```

#### Git guard (`guardGit`)

Each jail's git is `guardedGit`: stock git with `bin/git` replaced by
[`git-guard.sh`](./git-guard.sh), which refuses the subcommands that discard
uncommitted work. Everything else execs the real git untouched.

| command | refused |
|---|---|
| `stash` | always, except read-only `list` / `show` |
| `checkout` | with `--`, `-f`/`--force`, `-m`/`--merge` (branch switching passes) |
| `reset` | with `--hard`, `--merge`, `--keep` |
| `clean` | unless `-n` / `--dry-run` |
| `restore` | unless `--source=` |

Bypass for one command with `GIT_GUARD=off git …`; it prints a notice, so the
override shows in the transcript. A speed bump, not a boundary.

Why not `[alias] stash = !false`: git ignores aliases that hide a builtin.

It replaces git rather than shadowing it on PATH, so each jail carries exactly
one git. `guardGit = false` gives plain `pkgs.git`. Probes live in
[`git-guard.test.sh`](./git-guard.test.sh), run by the flake check against the
git a jail actually gets.

#### Sub-agents

Expose sibling agents inside a jail with `subagents` — a list of names
(`[ "pi" "dirge" ]`) or the string `"all"`. Each becomes a depth-guarded
`jailed-<name>` wrapper on the jail's PATH. A nested agent runs inside the
existing bwrap sandbox (it inherits the jail; it is **not** re-jailed), so it
sees the same workspace, network policy, and forwarded API keys.

```nix
(agents.makeJailedClaude {
  profile = "specDev";
  subagents = [ "pi" "dirge" ];   # claude can spawn jailed-pi / jailed-dirge
  maxSubagentDepth = 2;
})
```

`allowSelfAsSubagent = true;` is sugar that folds the agent's own name into
`subagents`. A single `JAILED_AGENT_DEPTH` counter is shared across all
agents, so total nesting depth (e.g. `claude → pi → dirge`) stops once
`maxSubagentDepth` is reached (default: `1`).

### Usage

Add this flake as an input, then call `mkJailedAgents`:

```nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
    agents.url = "github:davidlee/nix-config?dir=flakes/agents";
  };

  outputs = inputs @ { nixpkgs, flake-utils, ... }:
    flake-utils.lib.eachDefaultSystem (system: let
      pkgs = import nixpkgs { inherit system; };
      agents = inputs.agents.lib.${system}.mkJailedAgents { };

      # Forward project env into the jail via bwrap --setenv
      envOptions = with agents.combinators; [
        (try-fwd-env "DATABASE_URL")  # forward if set on host
        (set-env "CGO_ENABLED" "0")   # hardcode a value
      ];
    in {
      devShells.default = pkgs.mkShell {
        packages = [
          # your project tools ...
        ] ++ pkgs.lib.optionals pkgs.stdenv.hostPlatform.isLinux [
          (agents.makeJailedClaude {
            profile = "specDev";
            extraPkgs = with pkgs; [ go gopls ];
            extraOptions = envOptions;
          })
          (agents.makeJailedCodex {
            profile = "specDev";
          })
          (agents.makeJailedGemini {
            profile = "research";
          })
          (agents.makeJailedPi {
            profile = "specDev";
            allowSelfAsSubagent = true;
            maxSubagentDepth = 2;
          })
        ];
      };
    });
}
```

If the project depends on sibling repos (e.g. through a workspace symlink),
bind them into the jail. `workspaceDeps` binds read-only; `workspaceDepsRw`
binds read-write, for the deps the agents must write (DEC-081):

```nix
(agents.makeJailedClaude {
  profile = "specDev";
  workspaceDeps = [ "/home/you/dev/some-lib" ];   # read-only
  workspaceDepsRw = [ "/home/you/notes" ];        # read-write
})
```

```
workspaceDeps   ++ $JAIL_WORKSPACE_DEPS     ─> --ro-bind <src> /workspace/<basename>
workspaceDepsRw ++ $JAIL_WORKSPACE_DEPS_RW  ─> --bind    <src> /workspace/<basename>
host cwd (launch dir), bound last           ─> --bind    $PWD  /workspace/<project>
```

Each path is mounted at `/workspace/<basename>`, so a symlink like
`./some-lib → ../some-lib` resolves correctly inside the jail.
Paths must be absolute but do not need to exist at pure evaluation time.
Trailing slashes are normalized and shell metacharacters remain literal. Two
sources with the same basename fail evaluation instead of silently shadowing
one another, within a list or across the two, so a path cannot be in both.
The launch dir is bound after the deps, so when a dep shares the project's
basename, the project is the one visible (DEC-082).

Before SL-018, `workspaceDeps` bound read-write. A consumer whose agents write
a dep moves it to `workspaceDepsRw` (or `JAIL_WORKSPACE_DEPS_RW`).

For machine-local dependencies, `JAIL_WORKSPACE_DEPS` (read-only) and
`JAIL_WORKSPACE_DEPS_RW` (read-write) may contain newline- or colon-separated
absolute paths. They are read only during impure evaluation and merged with
the static list of the same mode; under pure evaluation an unset or
inaccessible value is simply ignored. `workspaceDepsFromEnv = false` makes a
jail ignore both, so its evaluation no longer reads the environment; the
static lists still bind.

### Updating agents

The pin lives in `agents/flake.lock`. Bump it once:

```
cd ~/flakes/agents && nix flake update llm-agents
```

Projects on dev-envs (`use_dev_envs`, template `_templates/dev-env`) read this
flake live via `--override-input`, so the bump lands on their next direnv reload
with no per-project lock update. So do the projects not yet migrated, on
`use agents_dev` (`envrc/agents.sh`, CHR-030). Both helpers evaluate impurely
only when `JAIL_WORKSPACE_DEPS` or `JAIL_WORKSPACE_DEPS_RW` is set: those are
read with `getEnv`, which a pure evaluation answers with "". The host picks it
up on `nix flake update agents` + `just home-switch`. A project that deploys
production jails keeps `agents` as an input; refresh its lock with
`nix flake update agents`.

Then from the project directory:

```
$ jcl   # or jpi, jcx, jsh; jailed-claude and friends are the long names
```

### Environment variables

The jail starts with a clean environment — host env vars do **not** pass
through automatically. Use `combinators` via `extraOptions` to forward them:

| Combinator | Effect |
|---|---|
| `set-env "NAME" "value"` | Set a fixed value inside the jail |
| `fwd-env "NAME"` | Forward from host (errors if unset) |
| `try-fwd-env "NAME"` | Forward from host (skipped if unset) |

All combinators are available at `agents.combinators` (re-exported from
jail.nix). See the usage example above.

**bwrap itself starts with an empty environment**, in every jail. bwrap's
`--clearenv` empties only the agent's environment, not bwrap's own, and bwrap
runs as PID 1 in the jail's pid namespace under the same uid: the agent can
read `/proc/1/environ`. Exec'd with the launching session's environment, bwrap
would hand the agent every key in it. So jail.nix gets a `bwrap` that is
`env -i <bubblewrap>/bin/bwrap "$@"` (`bwrapEmptyEnv` in
`jailed-agents.nix`).

```
launcher (bash, session env) ── expands $VARS, ~, $(…), <(printf …) into argv / FDs
   └─exec─> bwrapEmptyEnv ──exec env -i──> bwrap (environ empty)
                                             └─> agent (--clearenv + --setenv …)
```

This is safe because the launcher has expanded every value before the exec:
`set-env`/`fwd-env` values into argv, the gateway key into the `--args 22`
pipe, which survives the exec. bwrap reads only `HOME`
from its own environment, and only without `--chdir`, which every jail passes.

### Model access

A jail reaches models through the LLM gateway ([Gateway mode](#gateway-mode-gateway))
and no other way: no provider key enters a jail, and nothing in the lib runs
`op` (IMP-051). A jail without `gateway` reaches no model unless its agent
signs in on its own (claude, codex). Provider keys resolved by 1Password
`op run` were removed; IMP-051 names the commit to revert for them.

### Gateway mode (`gateway`)

A jail can hold one key for a local LLM gateway. The
argument is three strings, plus an optional fourth in socket mode
(`clientDirectory`, below); `gatewayClient` builds the three for this repo's
gateway:

```nix
(agents.makeJailedPi {
  gateway = agents.gatewayClient "pi";
  # = {
  #   keyFile      = "$HOME/.config/llm-gateway/keys/pi"; # a shell word, expanded at run time
  #   url          = "http://127.0.0.1:4000/v1";
  #   runDirectory = "/run/llm-gateway";
  # }
})
```

`gatewayClient "<client>"` takes the key file's name; the address comes from
`agents/gateway.nix`. A hand-built value of the same three strings points the
key and URL at any other OpenAI-compatible endpoint that takes a bearer key,
but a jail with pi in it still gets the models listed in `gateway.nix`: the
generated `models.json` always describes this repo's gateway. The gateway itself is described in the top-level
README, § LLM gateway.

Effect:

- The launcher reads `keyFile` with a shell builtin and passes it as
  `LLM_GATEWAY_KEY` over `--args 22` (not argv). `LLM_GATEWAY_URL` is plain
  env.
- The wrapper fails with a message in two cases: the key file is unreadable
  (issue one: `llm-gateway issue … --out <keyFile>`), or the directory the jail
  reaches the gateway through is missing (the gateway is not running;
  `just system-switch`). That directory is `runDirectory`, or in
  [socket mode](#socket-mode) `/run/llm-gateway-client`.

#### Socket mode

A gateway jail whose profile has no network (`offline`) cannot reach
`127.0.0.1:4000`: the relay's listener is in the host's network namespace.
It reaches the gateway through the relay's second listener, a unix socket,
and the URL stays `http://127.0.0.1:4000/v1`.

```
jail (no network)                                          host
 agent ─TCP─> 127.0.0.1:4000 ─> socat ───────────────────> /run/llm-gateway-client/api.sock
              (in-jail forwarder)   ro-bound directory       (user, 0600)
                                                                   │
                       llm-gateway-relay ──> /run/llm-gateway/api.sock ──> llm-gateway
```

- The profile's `network` flag alone selects it. No option sets it.
- The jail binds the directory `/run/llm-gateway-client` read-only, not the
  socket file: a file bind pins one inode and goes stale when the relay
  replaces the socket. The jail cannot replace the socket either.
- `socat` listens on the jail's own `127.0.0.1:4000` and relays each
  connection to the socket. The agent starts only once it is listening, and
  keeps the wrapper's PID, signals and exit status.
- The wrapper's pre-flight checks `/run/llm-gateway-client` rather than
  `runDirectory`. `/run/llm-gateway` is not bound.
- The forwarder is the jail's outermost entry wrap: a `wrap-entry` in
  `extraOptions` (a declared forward, a check's entry) runs once it listens.
- `clientDirectory` (optional, socket mode only) replaces the host side of
  that one bind and of the pre-flight: a shell word expanded at run time, as
  `keyFile` is. The jail side, `/run/llm-gateway-client`, and the forwarder's
  dial path stay. It exists for dev-envs' `jailed-<name>-check`, which points
  it at a fixture gateway (DEC-131); production jails never set it. With
  network it is an evaluation error. `runDirectory` keeps its one meaning.
- The socket is owned by the user (mode `0600`), so any process of that user
  can open it; the gateway still wants the key (`LLM_GATEWAY_KEY`).

Failures:

| message | meaning |
|---|---|
| `socket forwarder exited before listening on 127.0.0.1:4000` | `socat` died at start; its own error precedes it (for example address in use) |
| `socket forwarder not listening on 127.0.0.1:4000 after 2 s` | `socat` is running but never listened |
| `a socket forwarder on 127.0.0.1:4000 needs a jail without network (DEC-076)` | an evaluation error: the jail shares the host network namespace, where the forwarder would listen on the host's loopback and collide with the relay's own listener |

The forwarder is `gateway-forwarder.nix`: two parts, the socket directory's
bind and `socket-forwarder.nix`'s `forwarderEntry`, which holds the readiness
logic.
`forwarderEntry` alone serves any socket a jail binds in itself, on any port,
with the same messages and guard.

A jail without `gateway` can take the same path, for a client that holds its
own key file: put `agents.gatewaySocketOptions` in `extraOptions`. There is no
pre-flight then, and the same evaluation error guards a jail with network.

In such a jail the gateway is the only direct network path. What it can spend
is bounded by the key's models and budget. Any other host unix socket bound
into the jail is the jail definition's to audit.

#### pi in gateway mode

pi reads its providers only from `~/.pi/agent/models.json`, which the
persisted home shares with every jail on it. With pi in a gateway jail, a
generated `models.json` from the store is bound read-only over it: one
provider, `llm-gateway`, with the literal `baseUrl` (`url`), `apiKey`
`$LLM_GATEWAY_KEY` (read from the environment per request) and one model per
served alias, selected as `llm-gateway/<alias>`. The name keeps any stored
`auth.json` credential for a built-in provider from matching it.

| jail | bind |
|---|---|
| `gateway` set, pi the agent (`makeJailedPi`, under any `name`, e.g. `pi-research`) | yes |
| `gateway` set, pi a subagent (`subagents = [ "pi" ]`, or `"all"`) | yes |
| `gateway` set, no pi (eca) | no |
| no `gateway` | no: the shared file, unchanged |

A nested pi runs in its parent's jail, so it sees the parent's bind and
key. The file is read-only inside: edit `models.json` from the host or a
non-gateway jail.

**A home should already hold a `models.json`.** Where the persisted home has
none, bwrap creates the bind target as an empty file there, and pi then
warns about it in every later non-gateway jail on that home;
`{"providers":{}}` loads cleanly. The research home's is tracked in the home
repo. The launcher does not seed the file: that would be a host-side write
inside a home the jail can write, which follows any symlink the jail planted.

**Adding a served model** is an entry in `agents/gateway.nix` with `model`,
`provider` and an optional `pi` block: pi gives a custom model no built-in metadata,
so copy `compat`, `thinkingLevelMap` and the limits from pi's built-in entry
for the upstream model, and check it through the gateway (`--thinking off`
gives no reasoning tokens). A served model without `pi` is served but not
listed in pi's `models.json`. The gateway side (price map, key model lists) is in the top-level
README, § LLM gateway.

### quotient forms

`quotientFormFamily` builds a project's quotient form family (the read and
write jails quotient's `pi_agent` runs a delegate in; `quotient help form`). It
calls quotient's `lib.mkFormFamily` with this lib's `pkgs`, `jail-nix` and pi,
and merges the gateway wiring into the caller's own `env`, `secretEnv` and
`piFiles`:

| arg | gets |
|---|---|
| `env` | `LLM_GATEWAY_URL` |
| `secretEnv` | `LLM_GATEWAY_KEY`, from the environment if set, else the client's key file, at launch |
| `piFiles` | `models.json` (`piGatewayModels`) |

```nix
formFamily = jailLib.quotientFormFamily {
  inherit quotient;            # the flake or its lib; this flake takes no quotient input
  # client = "pi";             # gateway key, ~/.config/llm-gateway/keys/<client>
  packages = toolchain;        # the rest goes to mkFormFamily as given
};
# formFamily.read, formFamily.write; quotient.lib.checkFormFamily { family = formFamily; … }
```

`network = false` is refused: the form reaches the gateway over TCP.

**Posture.** A form's `options` are the lib's `posture`, then the caller's own
`options` (IMP-052). The posture is the confinement half of
[Sandbox defaults](#sandbox-defaults): host doctrine, host git excludes, the
ssh push block, the sandboxed git identity, guarded git and the common tools.
`makeJailedAgent` applies the same function to its own combinators, so the
two cannot drift. `postureFlags` sets its flags; a form defaults
`sandboxGitIdentity` to `true` (a form runs a delegate):

```nix
formFamily = jailLib.quotientFormFamily {
  inherit quotient;
  postureFlags.hostDoctrine = false;           # nixDoctrine, sandboxGitIdentity, blockSshGitPush, guardGit too
  options = c: projectOptions c;               # the project half, after the posture
};
```

- **Write the project half once**, as `c: [ … ]`, and pass it to both
  builders: `options = projectOptions` here, `extraOptions = projectOptions
  jailLib.combinators` in a jail. That holds because both take the combinator
  set of this lib's jail.nix pin; go through `quotientFormFamily`, not
  `mkFormFamily` with another pin.
- **PATH**: quotient adds `packages` before `options`, so the posture's tools
  (guarded git included) come before a form's `packages`. A project that needs
  its own build of a common tool adds it with `c.add-pkg-deps` in `options`.
- **The bwrap line stays plain words.** quotient's check refuses a process
  substitution or `$(…)` on it, so the posture's launch-time binds (doctrine's
  closure, the excludes file) are `add-runtime` code that appends to
  `RUNTIME_ARGS`. The check lists them as runtime binds it cannot see.
  The project half follows the same rule: forward a host variable with
  `jailLib.tryFwdEnv c "NAME"`, not jail.nix's `try-fwd-env`, whose
  `${NAME+…}` the check refuses.

### quotient relay (`quotient`)

A jail can use the host's quotient as an MCP server: `quotient` in the jail is
a relay to a quotient running on the host (`quotient-relay.nix`). The relay's
quotient is never nested. Its policy, approvals and run evidence stay out of the jail, and
its delegates run in the host's forms as usual. Those forms carry no relay,
so delegates cannot call quotient themselves.

**Off in every jail (DEC-122).** quotient exists so an unjailed orchestrator can
drive pi with confinement. A jail already confines, so a jail delegates through
`subagents`, the pi subagent extension, or [in-jail quotient](#in-jail-quotient-quotientserver).

| route from a jail | runs | permissions | ceilings, evidence |
|---|---|---|---|
| pi subagent extension (jailed pi) | in the jail | the jail's | none of quotient's |
| `subagents` (e.g. jailed claude runs pi) | in the jail, depth-guarded | the jail's | none of quotient's |
| in-jail quotient, `pi_agent` | in the jail, in a nested form | the form's, within the jail's mounts | yes; they bind delegates, not the agent |
| this relay, `pi_agent` | host, in a form | the form's; root is the launch dir | yes, out of the jail's reach |

**What it is for.** Dispatching to other repos, from a jail declared for that
purpose (IDE-010). That jail does not exist yet: its roots are a declared subset
of its workspace deps, each `ro` or `rw`, which needs per-root capability in
quotient (quotient:IDE-009). The agent writes the delegates' prompts, so its real
write reach is the union of its `rw` roots. Until then the relay gains no other
repository (`roots` below). Single-repo delegation is
[in-jail quotient](#in-jail-quotient-quotientserver).

**Only bare `quotient` is relayed.** With arguments the shim refuses and exits 69,
so in a relay jail `quotient reduce` and `help` are for the host. A jail with neither the relay
nor `quotientServer` has no `quotient` at all.

```
host                                         jail
launcher ($PWD: the root)
 ├─ quotient-jail-listener DIR  (pdeathsig) ◄── DIR/socket, read-only ── /run/quotient/mcp.sock
 │    per connection: narrowed policy,                                        ▲
 │    cd root, exec quotient ─► forms ─► pi delegates     `quotient`: socat STDIO ─┘
 └─ exec bwrap
```

- **Off by default.** `quotient = true` enables it. quotient's delegates have
  network, even from an `offline` jail. With `mountLaunchDir = false` it is
  refused, because there is no root to grant.
- **The host's quotient**, found on the launching `PATH`, as with host
  doctrine, so there is no pin. If it is not installed, or the launch dir is
  outside every root of the host policy (which the launcher reports), the jail
  starts without the relay. `quotient` in the jail then says so.
- **Narrowed policy.** Each connection runs under the host policy, rebuilt at
  connect time so that host edits (such as `enabled: false`) take effect on
  the next connection:
  - `roots` is the launch dir alone, so the jail gains no reach into other
    projects.
  - `exposure` is kept only inside the launch dir.
  - With `readOnlyLaunchDir`, write profiles, the write form and all
    exposure are removed.
- **Lifetime.** The listener dies with the launcher, through `setpriv
  --pdeathsig`, and removes its directory. Each connection is a fresh
  `quotient`, which ends at end-of-input together with its runs.
- **Registration** is per agent and per persisted home, done once, with the
  same command as on the host: `pi mcp add quotient -- quotient`, or `claude
  mcp add quotient quotient`.
- **Paths.** Delegates run at the host path of the launch dir, while the jail
  sees it at `/workspace/<project>`. Leave out `pi_agent`'s `cwd`, since it
  defaults to the root. A `/workspace/…` path is refused unless it resolves
  to the root on the host. `artifacts.dir` names a host path that the jail
  cannot read.

### zmx state relay (`zmx-state`)

A jail launched inside a host zmx session can advertise `state` on that session
(`zmx-state-relay.nix`, IMP-070). The jail has no `ZMX_SESSION` and no zmx socket:
a session's socket is a whole client, and a jail holding it could `zmx send`. It
gets `zmx-state VALUE` instead, which relays over a socket bound into that jail
alone. `working` and `blocked` are written; anything else is ignored. The session
is the launcher's, so the jail never names it. The reply is the session's labels.

Every jail carries it; a form does not. With no `ZMX_SESSION` at launch, or no
`zmx-state` on the launching PATH, no listener runs and `zmx-state` does nothing.
The relay runs the host's `zmx-state`, since the session's daemon is the host's.
So a jailed harness's state also reaches each orrery window that shows the
session, as on the host (zmux IMP-022). Like the
quotient relay, the listener comes from `launch-relay.nix`.

The harness hooks arrive the same way: `zmx-state-claude` and `zmx-state-codex` on
PATH link into zmux's `harness/`, so a hook finds its `advertise.sh` without a
checkout. The persisted home names them: `.claude/settings.json`, and for Codex
`.codex/hooks.json` and `tui.terminal_title = []` in `config.toml`. Codex wants the
hooks trusted through `/hooks` in the jail, again after any change to them, and
`--no-daemon`, which `jcx` passes. Pi's comes from its pin in the home's
`settings.json`.

### Postal launch (`postalHarness`)

A Claude, Codex or pi jail registers itself with postal as a launch, so the
harness inside can send and receive project mail (`postal-launch.nix`, postal
SL-004 DEC-014). Before bwrap, the launcher runs the host's `postal-launch
<harness> --jail-path /run/postal`, found on the launching PATH as the zmx state
relay finds `zmx`; agents/ takes no postal input. On success the jail gets the
launch's directory read-only at `/run/postal`, and `POSTAL_SOCKET` and
`POSTAL_RUN`. The broker creates the socket in that directory after the jail
starts.

`makeJailedClaude`, `makeJailedCodex` and `makeJailedPi` set `postalHarness` to
their agent's name, so `makeJailedPi { name = "pi-research"; }` registers as
`pi`. Every other maker, and `makeJailedAgent` itself, leaves it null.
`postalHarness = null` turns it off; `hostIntegrations = false` drops it with
the other host facilities, as declared jails do.

Every outcome starts the jail:

- outside a zmx session, `postal-launch` declines silently: no messaging;
- `postal-launch` missing from PATH: one warning, inside zmx or not;
- `postal-launch` failing: its own line;
- an incomplete result, or a launch directory that does not exist: one warning.

`checks.postal-launch` (`postal-launch-test.nix`) builds jails through the
makers, with a stub `postal-launch` and the fake bwrap, and covers each case.

### In-jail quotient (`quotientServer`)

`quotientServer = { package; forms; }` puts the real quotient in a jail
(`quotient-in-jail.nix`, DEC-123): the server runs in the jail, and its delegates
run in the family's forms, nested. Off unless a jail declares it. dev-envs sets it
on `jailed-claude`, `jailed-codex` and `jailed-shell`, with its pinned quotient and
its own form family; `jailed-pi` and `jailed-pi-research` do not take it.

```
host                               jail
~/.config/quotient/profiles ─ro─►  ~/.config/quotient/profiles
store: policy.json ──────────ro─►  ~/.config/quotient/policy.json
                                   claude / codex ─MCP, stdio─► quotient
                                     └─ per call: form (nested bwrap) ─► pi delegate
LLM gateway, 127.0.0.1:4000  ◄─────────── LLM_GATEWAY_KEY over TCP ───────┘
```

It is refused with the relay, without `gateway` (delegates use the jail's key) and
in a profile without network (they reach the gateway over TCP).

| jail | registered by | check |
|---|---|---|
| `claude` | `--mcp-config=<store file>` at launch | the session's init line (below) |
| `codex` | `-c mcp_servers.quotient.…` at launch; `env_vars` names the gateway key and URL | `jailed-codex mcp list` |
| any other name | not registered; `quotient` is on PATH | |

**`claude mcp list` does not show it,** and `mcp get quotient` says there is no
such server: both read stored config only, never `--mcp-config`. The init message
does: `jailed-claude -p "say ok" --output-format=stream-json --verbose --max-turns 1`
shows `quotient` as `connected`, source `dynamic`, and its `mcp__quotient__*` tools,
even with no login. `--mcp-config` wins over a project `.mcp.json` entry of the same
name. `codex exec` prints no startup line for a server.

**Policy.** The jail's own, in a read-only store directory at `~/.config/quotient`.
Its root is `/workspace`, so the jail's mounts are the limit of what it can name; a
form sees only the call's root under `/workspace`. It names the forms itself, so
nothing needs approving in a jail. The maxima and the profile map copy the host
policy's values by hand, since that dotfile is outside the flake: a new profile
needs a line in `quotient-in-jail.nix`.

**Profiles** are the host's directory, bound read-only onto the store one
(DEC-126). With it empty or missing the server still starts, and a call is refused
`profile-unknown`, naming the directory.

**Boundary.** Protection binds delegates, not the agent. quotient's `hostile-audit`
script passes for both forms nested in a jail, and the agent can write none of
`approvals.json`, `policy.json` or the profiles. But by design it can reach run
evidence, start its own server and kill this one (quotient:DEC-071), so this is not
an adversarial boundary; where a control must bind an untrusted agent, that is the
relay.

**Delegates.**

- `read` cannot write its root; `write` can, and the jail's other mounts are out of
  its view.
- They reach the gateway, and HTTPS directly (`curl`, `git ls-remote`). A jail has
  no store database, so jail.nix cannot find the store targets of `/etc/ssl` and the
  like; `quotientFormFamily` binds them itself when `/nix/var/nix/db` is absent, and
  adds nothing on the host (DEC-125). `path … is not valid` lines in a form's
  `stderr.log` are that failed query and are harmless.
- A project whose repository sits above it (`outerGitDir`, so this repo) gets no
  repository in a delegate, though `git` is on its PATH: `outerGit`'s guard needs
  the launch dir's parent to be `$HOME`.

`quotient reduce` works in these jails, so satan's `pi-report-test.sh` runs its
reducer section there.

### Jail scan

A flake check over built launchers as text (`jail-scan.nix`, IMP-051). From
each launcher it follows the scripts it execs, the `--args` files it opens and
the nested `-jailed-` launchers on its PATH, and fails on a forbidden string or
a bare argument matching a forbidden path. A positive control (a synthetic
launcher binding `controlBind` through an args file) must fail the same walk,
and a scan of no scripts fails.

```nix
checks.op-unjailed = jailLib.opUnjailed (lib.attrValues jailPkgs);
checks.socket-unjailed = jailLib.mkJailScanCheck {
  name = "socket-unjailed";
  launchers = lib.attrValues jailPkgs;   # each one's bin/* is scanned
  literals = ["my-socket"];              # fixed strings, anywhere
  tokens = ["/run/user/[0-9]+/?"];       # extended regexes, a whole argument
  controlBind = "--bind /run/user/1000 /run/user/1000";
};
```

`opUnjailed` refuses `op`, 1Password's sockets and every ancestor bind that
would expose them (`/`, `/run`, `/run/wrappers`, `/run/user/<uid>`,
`$XDG_RUNTIME_DIR`). This flake runs it over its own test jails.

A guard for known paths, not proof: it misses indirection
(`B=/run; --bind "$B"`), helpers not named `-jailed-`, and arguments computed
at run time (`RUNTIME_ARGS`, the closure binds), which it reads as code, not
as the paths they produce.

### makeJailedAgent options

| Option | Default | Description |
|---|---|---|
| `name` | required | Jail name (binary becomes `jailed-<name>`) |
| `agent` | required | Agent package derivation |
| `profile` | `"specDev"` | Sandbox profile (see table above) |
| `extraPkgs` | `[]` | Additional packages available in the jail |
| `extraOptions` | `[]` | Additional jail.nix combinators |
| `workspaceDeps` | `[]` | Absolute paths to sibling repos; each is bound read-only at `/workspace/<basename>` |
| `workspaceDepsRw` | `[]` | As `workspaceDeps`, bound read-write |
| `workspaceDepsFromEnv` | `true` | Merge `JAIL_WORKSPACE_DEPS` into `workspaceDeps` and `JAIL_WORKSPACE_DEPS_RW` into `workspaceDepsRw` (impure evaluation). `false`: ignore both |
| `mountLaunchDir` | `true` | Bind the host cwd at `/workspace/<project>` and start there. `false`: bind nothing, start in `$HOME` |
| `persistedHome` | `null` | Name of the persisted home (`[A-Za-z0-9][A-Za-z0-9._-]*`). `null`: the profile's |
| `ephemeralHome` | `false` | No persisted home: `~` is jail.nix's tmpfs, discarded on exit, holding only the binds named into it (pi's `models.json`, a caller's mounts). Excludes `persistedHome` |
| `hostIntegrations` | `true` | `false` drops the host facilities no jail declares: `JAIL_WORKSPACE_DEPS{,_RW}` (as `workspaceDepsFromEnv = false`), the malebolge bridge, the host git excludes and the zmx state relay (nemesis:DEC-237) |
| `subagents` | `[]` | Sibling agents to expose as depth-guarded `jailed-<name>` wrappers inside the jail. List of names from `agentsByName` (`[ "pi" "dirge" ]`) or the string `"all"`. Nested agents inherit the jail (not re-jailed). |
| `allowSelfAsSubagent` | `false` | Sugar: fold the agent's own `name` into `subagents` (bounded self-recursion) |
| `maxSubagentDepth` | `1` | Maximum nested `jailed-<name>` depth (shared counter across all agents) before the wrapper refuses to recurse |
| `blockSshGitPush` | `true` | Disable Git pushes over SSH. HTTPS is unaffected. |
| `sandboxGitIdentity` | per profile (true for `specDev` only) | Override git author/committer |
| `guardGit` | `true` | Refuse work-discarding git subcommands (see [Git guard](#git-guard-guardgit)) |
| `hostDoctrine` | `true` | Bind the host's doctrine install root (`~/.local/share/doctrine/bin`) at its own path and on `PATH`, and the store paths it links against, read-only (see [Sandbox defaults](#sandbox-defaults)) |
| `nixDoctrine` | `null` | A doctrine package whose `bin/` is bound read-only, with its closure, at `/run/doctrine-nix-bin` and never put on `PATH`: a reference build only a caller naming `/run/doctrine-nix-bin/doctrine` runs. Forms take it as `postureFlags.nixDoctrine` |
| `quotient` | `false` | The host's quotient as `quotient`, an MCP relay narrowed to the launch dir (see [quotient relay](#quotient-relay-quotient)) |
| `quotientServer` | `null` | `{ package; forms; }`: the real quotient in the jail, its delegates nested. Excludes `quotient`; needs `gateway` and network (see [In-jail quotient](#in-jail-quotient-quotientserver)) |
| `gateway` | `null` | `{ keyFile; url; runDirectory; clientDirectory?; }`: run against an LLM gateway, the only model access (see [Gateway mode](#gateway-mode-gateway)). `gatewayClient "<client>"` builds it; with pi in the jail, binds the generated `models.json`. A profile without network uses [socket mode](#socket-mode) |

## helium

Packaged [Helium](https://github.com/imputnet/helium-linux) browser. Linux only.
