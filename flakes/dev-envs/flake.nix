{
  description = "Personal development environments: a project's dev-tools and env, in five jails, two forms and a shell";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

    # The jail library, declared by remote like the root flake's `emacs` and
    # `agents`; a read-only recipe overrides it to the in-tree checkout, so an
    # edit there lands without a push. `path:./agents` could not work: it would
    # have to resolve inside this flake's own store copy, where no such
    # directory exists (`?dir=flakes/dev-envs` and the Mac both hit it).
    agents.url = "github:davidlee/nix-config?dir=flakes/agents";

    # quotient's form-family builder. Passed in here rather than carried by
    # every project — which is the whole point of the split.
    quotient.url = "github:davidlee/quotient/v0.6.1";

    # The project whose tools this environment carries. A RELATIVE path, so the
    # lock records `path = "./stub-project"` and a store copy still resolves it.
    # Every real use overrides it, read-only:
    #   --override-input project "git+file:$(git rev-parse --show-toplevel)"
    #   --no-write-lock-file
    # Without the second flag the override is written into this lock and pins
    # one machine's checkout (ISS-006's class of bug).
    #
    # Source only (`flake = false`), evaluated by flake-compat against the
    # project's OWN flake.lock: as a flake input, an overridden project's
    # inputs are relocked under this flake (Lix 2.95.4: reusing this lock's
    # entries for the stub, or locking fresh), so its tools would be built at
    # pins it never chose (SL-023 PHASE-05 F-1; checks.project-pins).
    project = {
      url = "path:./stub-project";
      flake = false;
    };
    flake-compat = {
      url = "github:edolstra/flake-compat";
      flake = false;
    };

    # A pinned reference Doctrine, mounted at /run/doctrine-nix-bin in every
    # jail and form, never on PATH (DEC-109). Built locally on each lock bump.
    doctrine.url = "github:davidlee/doctrine";
  };

  # `...` is not decoration: nix passes `self` and `...` too, and a strict
  # pattern fails with "called with unexpected argument 'self'".
  outputs = {
    nixpkgs,
    agents,
    quotient,
    project,
    flake-compat,
    doctrine,
    ...
  }: let
    # bubblewrap is Linux-only, and the direnv helper refuses any other host
    # before it touches nix, so there are no Darwin outputs to define: an
    # attribute that cannot evaluate poisons `nix flake check`.
    systems = ["x86_64-linux" "aarch64-linux"];
    forAll = f: nixpkgs.lib.genAttrs systems f;

    perSystem = system: let
      pkgs = nixpkgs.legacyPackages.${system};
      inherit (pkgs) lib;

      # The jail's SANDBOX comes from here; its TOOLS come from the project.
      devEnvLib = import ./dev-env.nix;
      jailLib = agents.lib.${system}.mkJailedAgents {inherit pkgs;};

      # The producer contract, named once, so its absence says what to do
      # instead of naming an attribute path at the bottom of a stack trace.
      projectFlake = (import flake-compat {src = project;}).outputs;
      devTools =
        projectFlake.packages.${
          system
        }.dev-tools or (throw ''
          dev-envs: the project flake exposes no packages.${system}.dev-tools.
          The producer contract is packages.<system>.dev-tools = buildEnv { … }:
          every tool the project's gate needs.
        '');

      # What the project's tools need beyond packages (DEC-114). Absent: nothing.
      inherit (jailLib) hostDevEnv;
      devEnv = devEnvLib.checkDevEnv {
        inherit lib;
        hostNames = devEnvLib.hostNames hostDevEnv;
        jailAgents = lib.attrNames jailAgents;
        reservedJails = map (lib.removePrefix "jailed-") (lib.attrNames jails);
      } (devTools.devEnv or {}); # passthru attributes sit on the derivation itself
      env = hostDevEnv.env // devEnv.env;
      envOptions = c:
        lib.mapAttrsToList c.set-env env
        ++ map (jailLib.tryFwdEnv c) devEnv.hostEnv;
      # A repository above the project, read-only. `parent` is where the launch
      # directory's parent lands: jails mount it under /workspace, forms at its own path.
      outerGitOptions = parent: c:
        lib.optional (devEnv ? outerGitDir) (jailLib.outerGit c {
          gitDir = devEnv.outerGitDir;
          inherit parent;
        });
      nixDoctrine = doctrine.packages.${system}.default;
      # A project's throwaway Postgres. The server comes from the project's own
      # tools, so a project that wants one states it in dev-tools.
      devDb = pkgs.writeShellApplication {
        name = "dev-db";
        runtimeInputs = with pkgs; [coreutils gawk];
        text = builtins.readFile ./dev-db.sh;
      };
      tools = [devTools devDb] ++ hostDevEnv.packages; # a buildEnv is ONE derivation, not a list

      # Quotient's write-denial probe, from the quotient that built the forms. The
      # shell's alone: it starts its own server and reaches the host's gateway.
      hostileAudit = pkgs.writeShellApplication {
        name = "quotient-hostile-audit";
        # bashInteractive: the probe's ambient check needs `compgen`, and a shell's
        # own bash has none, so that check would pass silently.
        runtimeInputs = with pkgs; [bashInteractive coreutils gnugrep nodejs_22];
        text =
          ''
            probe=''${HOSTILE_AUDIT_BIN:-${quotient}/scripts/hostile-audit}
          ''
          + builtins.readFile ./quotient-hostile-audit.sh;
      };

      # The real quotient in a jail (agents/quotient-in-jail.nix). Not in `jail`'s
      # defaults: two of the five jails do not take it.
      quotientServer = {
        package = quotient.packages.${system}.default;
        inherit forms;
      };

      # What every jail shares; only the agent and its subagent graph differ.
      # $PWD is bound read-write at /workspace/<project> and the jail starts
      # there (the library's default, DEC-078). Workspace dependencies arrive
      # through JAIL_WORKSPACE_DEPS{,_RW}, the library's own mechanism.
      # The project's `mounts` bind into each of these, not into a declared jail.
      jail = maker: args:
        maker ({
            profile = "specDev";
            gateway = jailLib.gatewayClient "pi";
            extraPkgs = tools;
            extraOptions = let
              c = jailLib.combinators;
            in
              envOptions c ++ outerGitOptions "/workspace" c ++ jailLib.audioOptions c ++ mountOptions c devEnv.mounts;
            inherit nixDoctrine;
          }
          // args);

      # Scratch (zmux:SL-001 PHASE-06): DEV_ENVS_HCOM_SCRATCH=1, under --impure,
      # builds the pi, claude and codex jails with the library's hcom option,
      # for the jail gates. Unset (and always under pure evaluation) it adds no
      # argument, so these jails are unchanged. PHASE-07 replaces it.
      hcomScratch = lib.optionalAttrs (builtins.getEnv "DEV_ENVS_HCOM_SCRATCH" == "1") {hcom = true;};

      # Subagent graphs are Doctrine's (doctrine:flake.nix).
      jails = {
        jailed-pi = jail jailLib.makeJailedPi ({
            allowSelfAsSubagent = true;
            maxSubagentDepth = 2;
          }
          // hcomScratch);
        jailed-pi-research = jail jailLib.makeJailedPi {
          name = "pi-research";
          profile = "research";
          allowSelfAsSubagent = true;
        };
        jailed-claude = jail jailLib.makeJailedClaude ({
            inherit quotientServer;
            allowSelfAsSubagent = true;
            subagents = ["pi"];
            maxSubagentDepth = 2;
          }
          // hcomScratch);
        jailed-codex = jail jailLib.makeJailedCodex ({
            inherit quotientServer;
            subagents = ["claude" "pi" "codex"];
          }
          // hcomScratch);
        jailed-shell = jail jailLib.makeJailedAgent {
          inherit quotientServer;
          name = "shell";
          agent = pkgs.zsh;
          subagents = ["pi" "claude"];
        };
      };

      # The jails a project declares (devEnv.jails; dev-env.nix holds the
      # vocabulary, nemesis:DEC-235). Each `jailed-<name>` starts empty: no launch
      # directory, a home discarded on exit, none of the host's integrations
      # (nemesis:DEC-237), no doctrine, quotient, subagents, git identity or
      # Postgres. It holds the gateway, the project's tools and env, and what it
      # declares: its mounts, and a forwarder per forward on its own port
      # (the agents library's forwarderEntry: the readiness logic lives there).
      jailAgents.pi = {
        maker = jailLib.makeJailedPi;
        # Its tools are its MCP servers' alone (nemesis:DEC-236).
        flags = ["--no-builtin-tools"];
      };
      mountOptions = c: map (m: c.unsafe-add-raw-args (devEnvLib.mountArgs lib m));
      forwardOptions = lib.concatMap jailLib.forwarderEntry;

      # A declaration's check variant, jailed-<name>-check (nemesis:SL-026
      # PHASE-02 EX-5), differs in two places only:
      #   - its entry runs the argv given at launch, a path inside the jail,
      #     with pi's real entry (its flags included) appended last. It is the
      #     innermost wrap, and the gateway forwarder the outermost, so it runs
      #     once every forwarder listens;
      #   - its gateway's host side, the key file and the client socket's
      #     directory, comes from JAIL_CHECK_GATEWAY_KEY and _DIR when set
      #     (gateway.clientDirectory, DEC-131), else the real ones.
      # Production names neither variable, so none can redirect a real jail.
      checkGateway = real:
        real
        // {
          keyFile = "\${JAIL_CHECK_GATEWAY_KEY:-${real.keyFile}}";
          clientDirectory = "\${JAIL_CHECK_GATEWAY_DIR:-${dirOf jailLib.gatewayFacts.clientSocket}}";
        };
      checkEntry = c: name: agent:
        c.wrap-entry (entry: let
          real = pkgs.writeShellScript "jailed-${name}-check-entry" ''
            set -- ${lib.escapeShellArgs agent.flags} "$@"
            exec ${entry}
          '';
        in ''
          if [ "$#" = 0 ]; then
            echo "jailed-${name}-check: no argv: give the check's entry, a path inside the jail" >&2
            exit 2
          fi
          exec "$@" ${real}
        '');

      # One declaration, as production or as its check: the same jail else.
      declaredJail = {check}: name: decl: let
        agent = jailAgents.${decl.agent};
        c = jailLib.combinators;
        gateway = jailLib.gatewayClient decl.agent;
      in
        agent.maker {
          name =
            if check
            then "${name}-check"
            else name;
          profile = "offline"; # the one `network` the vocabulary admits
          mountLaunchDir = false;
          ephemeralHome = true;
          hostIntegrations = false;
          gateway =
            if check
            then checkGateway gateway
            else gateway;
          hostDoctrine = false;
          nixDoctrine = null;
          extraPkgs = tools;
          extraOptions =
            envOptions c
            # First, so every forwarder's wrap encloses it.
            ++ lib.optional check (checkEntry c name agent)
            ++ mountOptions c (decl.mounts or [])
            ++ forwardOptions (decl.forwards or [])
            ++ lib.optional (!check) (c.set-argv (agent.flags ++ [(c.noescape "\"$@\"")]));
        };
      declaredJails = lib.mapAttrs' (n: d: lib.nameValuePair "jailed-${n}" (declaredJail {check = false;} n d)) devEnv.jails;

      # The check variant behind its one launch-time guard: both gateway
      # variables or neither, so a half-set fixture never meets a real key or
      # directory. Flake packages only, never on the shell's PATH.
      checkJail = name: decl: let
        jail = declaredJail {check = true;} name decl;
        refuse = set: unset: ''
          if [ -n "''${${set}:-}" ] && [ -z "''${${unset}:-}" ]; then
            echo "jailed-${name}-check: ${set} is set but ${unset} is not: set both (a fixture gateway) or neither (the real one)" >&2
            exit 2
          fi
        '';
      in
        pkgs.writeShellScriptBin "jailed-${name}-check" ''
          ${refuse "JAIL_CHECK_GATEWAY_DIR" "JAIL_CHECK_GATEWAY_KEY"}
          ${refuse "JAIL_CHECK_GATEWAY_KEY" "JAIL_CHECK_GATEWAY_DIR"}
          exec ${jail}/bin/jailed-${name}-check "$@"
        '';
      checkJails = lib.mapAttrs' (n: d: lib.nameValuePair "jailed-${n}-check" (checkJail n d)) devEnv.jails;
      allJails = jails // declaredJails;

      # A form is a delegate's world, so it carries the same tools and env as the jails.
      forms = jailLib.quotientFormFamily {
        inherit quotient;
        packages = tools;
        options = c: envOptions c ++ outerGitOptions "$HOME" c;
        postureFlags.nixDoctrine = nixDoctrine;
      };

      # Each execs its jail; jcl skips claude's permission prompts, as Doctrine's did.
      # Each starts in a session of its own, through zmx-new. That reads the caller's
      # argv for one-shot forms, so the flags baked in here sit behind a script.
      shorthand = name: bin: flags: let
        direct = pkgs.writeShellScript "${name}-direct" ''exec ${jails.${bin}}/bin/${bin} ${flags} "$@"'';
      in
        pkgs.writeShellScriptBin name ''exec ${lib.getExe jailLib.zmx-new} ${direct} "$@"'';
      shorthands = [
        (shorthand "jpi" "jailed-pi" "")
        (shorthand "jcl" "jailed-claude" "--dangerously-skip-permissions")
        (shorthand "jcx" "jailed-codex" "--no-daemon") # a shared daemon's hooks have no terminal
        (shorthand "jsh" "jailed-shell" "")
      ];

      # A jail's launcher is the gateway wrapper (agents/gateway-jail.nix
      # `wrap`), which checks the gateway and `exec`s the real launcher. This
      # follows exactly one `exec`: no loop, so a deeper chain fails at a check
      # rather than being chased. "" when there is none.
      #
      # Resolved through `builtins.readFile` because a store *reference* of the
      # wrapper is not a build input: reading it carries the reference in the
      # string's context, which is what puts the file in the sandbox.
      launcherOf = name: jail: "${lib.getBin jail}/bin/${name}";
      innerOf = launcher: let
        execTargets =
          lib.filter (l: lib.hasPrefix "exec ${builtins.storeDir}/" l)
          (lib.splitString "\n" (builtins.readFile launcher));
      in
        if execTargets == []
        then ""
        else lib.elemAt (lib.splitString " " (lib.head execTargets)) 1;

      # The jails, the unjailed agent CLIs (ahead of self-installed ones on
      # PATH, one pin with the jails) and the shorthands. No check variant.
      shellPackages = tools ++ lib.attrValues allJails ++ (with jailLib.unjailed; [pi claude codex]) ++ shorthands ++ [hostileAudit];

      # The stub probe's declared mounts, as both its variants bind them.
      probeMountGreps = ''
        grep -Fq -- '--ro-bind "$PWD"/tools/probe /probe' "$inner"
        grep -Fq -- '--ro-bind "$PWD"/tools/probe/pi-mcp.json "$HOME"/.pi/agent/mcp.json' "$inner"
        grep -Fq -- '--bind "$PROBE_SESSION_DIR" /session' "$inner"
        grep -Fq -- '--ro-bind "$XDG_RUNTIME_DIR"/nemesis-probe /run/probe' "$inner"
      '';
    in {
      packages =
        allJails
        // checkJails
        // {
          inherit devTools;
          quotient-read = forms.read;
          quotient-write = forms.write;
        };

      # The shell: shellPackages, with the project's env.
      devShells.default = pkgs.mkShell {
        packages = shellPackages;
        inherit env;
        shellHook = devEnvLib.doctrineWarning devTools;
      };

      checks = {
        # The contract, executable, for every launcher, declared jails
        # included: the bundle's own path (nothing flattens it into member
        # paths), the project's env name (set as given) and its hostEnv name
        # (in the runtime forwarding code), each found in the gateway wrapper
        # or the inner launcher.
        stub = let
          # `${NAME+x}` appears only in tryFwdEnv's runtime test, so a build-time
          # `--setenv STUB_HOST_ENV` would not satisfy it.
          needles = ["${devTools}" "--setenv STUB_DEV_ENV stub" "\${STUB_HOST_ENV+x}"];
          # The stub's project mount, in dev-envs' own jails alone.
          projectMount = ''--bind "$STUB_PROJECT_MOUNT" "$HOME"/.config/stub'';
          # Only a check variant may read these (nemesis:SL-026 PHASE-02 EX-5):
          # an inherited variable cannot redirect a real jail.
          absent = ["JAIL_CHECK_GATEWAY_"];
          grep = "${pkgs.gnugrep}/bin/grep";
          launcherCheck = name: jail: let
            needles' = needles ++ lib.optional (jails ? ${name}) projectMount;
            launcher = launcherOf name jail;
            inner = innerOf launcher;
          in ''
            files=('${launcher}')
            if [[ -n '${inner}' && -f '${inner}' ]]; then files+=('${inner}'); fi
            for needle in ${lib.concatMapStringsSep " " (n: "'${n}'") needles'}; do
              found=
              for f in "''${files[@]}"; do
                if ${grep} -qF -- "$needle" "$f"; then found=1; fi
              done
              if [[ -z $found ]]; then
                echo "dev-envs: ${name} lacks '$needle'" >&2
                failed=1
              fi
            done
            for needle in ${lib.concatMapStringsSep " " (n: "'${n}'") absent}; do
              for f in "''${files[@]}"; do
                if ${grep} -qF -- "$needle" "$f"; then
                  echo "dev-envs: ${name} holds '$needle' ($f)" >&2
                  failed=1
                fi
              done
            done
          '';
        in
          pkgs.runCommand "dev-envs-stub-check" {} ''
            failed=
            ${lib.concatStringsSep "\n" (lib.mapAttrsToList launcherCheck allJails)}
            if [[ -n $failed ]]; then exit 1; fi
            touch $out
          '';

        # The stub's jails.probe, built (nemesis:SL-026): socket mode to the
        # gateway, the declared mounts and forward, pi without its built-in
        # tools, and nothing undeclared. The forwarders sit in the entry's
        # wrap-entry chain, followed from the inner launcher.
        declared-jail = let
          outer = launcherOf "jailed-probe" declaredJails.jailed-probe;
          inner = innerOf outer;
          inherit (jailLib.gatewayFacts) clientSocket relayPort;
        in
          pkgs.runCommand "dev-envs-declared-jail-check" {nativeBuildInputs = [pkgs.gnugrep];} ''
            refute() {
              if "$@"; then
                echo "refute: holds, expected not to: $*" >&2
                exit 1
              fi
            }
            inner='${inner}'
            test -f "$inner"

            grep -Fq -- '--unshare-net' "$inner"
            grep -Fq -- '--ro-bind ${dirOf clientSocket} ${dirOf clientSocket}' "$inner"
            ${probeMountGreps}
            grep -Fq -- '--no-builtin-tools "$@"' "$inner"
            # No launch directory, no persisted home, no host integrations,
            # no project mounts.
            for absent in /workspace jail.nix/home malebolge -host-git-excludes-file \
              ZMX_SESSION doctrine quotient GIT_AUTHOR_NAME postgresql STUB_PROJECT_MOUNT; do
              refute grep -Fq -- "$absent" "$inner"
            done

            # Every wrapper in the entry's chain, outermost first.
            wrappers=()
            next="$(grep -o -- '-- /nix/store/[^ ]*-jail-wrapper/bin/[^ ]*' "$inner" | cut -c4-)"
            while [ -n "$next" ]; do
              wrappers+=("$next")
              next="$(grep -o -- '^exec /nix/store/[^ ]*-jail-wrapper/bin/[^ ]*' "$next" | cut -c6- || true)"
            done
            test "''${#wrappers[@]}" = 2
            grep -Fq -- 'TCP-LISTEN:${toString relayPort},bind=127.0.0.1' "''${wrappers[@]}"
            grep -Fq -- 'UNIX-CONNECT:${clientSocket}' "''${wrappers[@]}"
            grep -Fq -- 'TCP-LISTEN:7000,bind=127.0.0.1' "''${wrappers[@]}"
            grep -Fq -- 'UNIX-CONNECT:/run/probe/duel.sock' "''${wrappers[@]}"
            touch "$out"
          '';

        # jailed-probe-check (nemesis:SL-026 PHASE-02 EX-5): production's
        # mounts and forwards; the entry inside every forwarder, gateway
        # outermost, running the launch argv with pi's real entry last; the
        # gateway's host side from JAIL_CHECK_GATEWAY_*; and each refusal
        # before bwrap. Run live by `just declared-jail-live`.
        check-variant = let
          outer = launcherOf "jailed-probe-check" checkJails.jailed-probe-check;
          # The guard execs the gateway wrapper; innerOf follows that exec.
          gatewayOuter = innerOf outer;
          inherit (jailLib.gatewayFacts) clientSocket relayPort;
        in
          assert !(lib.elem checkJails.jailed-probe-check shellPackages);
            pkgs.runCommand "dev-envs-check-variant-check" {nativeBuildInputs = [pkgs.gnugrep];} ''
              refute() {
                if "$@"; then
                  echo "refute: holds, expected not to: $*" >&2
                  exit 1
                fi
              }
              # The gateway wrapper's own exec, followed here: innerOf's result
              # carries no store context, so it cannot be read again at eval.
              inner="$(grep -o -- '^exec /nix/store/[^ ]*' '${gatewayOuter}' | cut -c6-)"
              test -f "$inner"
              ${probeMountGreps}
              grep -Fq -- '--ro-bind "''${JAIL_CHECK_GATEWAY_DIR:-${dirOf clientSocket}}" ${dirOf clientSocket}' "$inner"
              refute grep -Fq -- '--ro-bind ${dirOf clientSocket} ${dirOf clientSocket}' "$inner"
              refute grep -Fq -- '--no-builtin-tools' "$inner"

              # The entry chain: gateway forwarder, declared forward, check entry.
              wrappers=()
              next="$(grep -o -- '-- /nix/store/[^ ]*-jail-wrapper/bin/[^ ]*' "$inner" | cut -c4-)"
              while [ -n "$next" ]; do
                wrappers+=("$next")
                next="$(grep -o -- '^exec /nix/store/[^ ]*-jail-wrapper/bin/[^ ]*' "$next" | cut -c6- || true)"
              done
              test "''${#wrappers[@]}" = 3
              grep -Fq -- 'TCP-LISTEN:${toString relayPort},bind=127.0.0.1' "''${wrappers[0]}"
              grep -Fq -- 'UNIX-CONNECT:${clientSocket}' "''${wrappers[0]}"
              grep -Fq -- 'TCP-LISTEN:7000,bind=127.0.0.1' "''${wrappers[1]}"
              real="$(grep -o -- 'exec "$@" /nix/store/[^ ]*-jailed-probe-check-entry' "''${wrappers[2]}" | cut -c11-)"
              test -n "$real"
              grep -Fq -- '--no-builtin-tools' "$real"

              # Refusals, before bwrap: one variable alone, a missing directory.
              export HOME="$TMPDIR"
              key="$TMPDIR/key"
              printf 'sk-dummy' > "$key"
              if JAIL_CHECK_GATEWAY_DIR="$TMPDIR" ${outer} 2> "$TMPDIR/err"; then exit 1; fi
              grep -Fq -- 'JAIL_CHECK_GATEWAY_KEY' "$TMPDIR/err"
              if JAIL_CHECK_GATEWAY_KEY="$key" ${outer} 2> "$TMPDIR/err"; then exit 1; fi
              grep -Fq -- 'JAIL_CHECK_GATEWAY_DIR' "$TMPDIR/err"
              if JAIL_CHECK_GATEWAY_DIR="$TMPDIR/no gateway" JAIL_CHECK_GATEWAY_KEY="$key" ${outer} 2> "$TMPDIR/err"; then exit 1; fi
              grep -Fq -- "(no $TMPDIR/no gateway)" "$TMPDIR/err"
              if JAIL_CHECK_GATEWAY_DIR="$TMPDIR" JAIL_CHECK_GATEWAY_KEY="$TMPDIR/no key" ${outer} 2> "$TMPDIR/err"; then exit 1; fi
              grep -Fq -- "$TMPDIR/no key" "$TMPDIR/err"
              touch "$out"
            '';

        dev-env = import ./dev-env-test.nix {inherit pkgs devEnvLib hostDevEnv;};

        dev-db = pkgs.runCommand "dev-db-check" {nativeBuildInputs = [devDb pkgs.postgresql_18];} ''
          bash ${./dev-db-test.sh}
          touch $out
        '';

        quotient-hostile-audit = pkgs.runCommand "quotient-hostile-audit-check" {nativeBuildInputs = [hostileAudit pkgs.gnugrep pkgs.findutils];} ''
          bash ${./quotient-hostile-audit-test.sh}
          touch $out
        '';

        # The project keeps its pins: its tools are built at its own lock, not
        # at this flake's. The stub's lock pins a nixpkgs this flake does not,
        # so a consumer that relocks the project fails here. Meaningful under
        # --override-input project, as `use_dev_envs` runs it (`just test`).
        project-pins = let
          lock = builtins.fromJSON (builtins.readFile "${project}/flake.lock");
          want = lock.nodes.${lock.nodes.${lock.root}.inputs.nixpkgs}.locked.rev;
          got = devTools.nixpkgsRev;
        in
          pkgs.runCommand "dev-envs-project-pins-check" {} (
            if got == want
            then "touch $out"
            else ''
              echo "dev-envs: the project's dev-tools were built at nixpkgs ${got}, its lock pins ${want}" >&2
              exit 1
            ''
          );

        # The only static guard on the forms' bwrap line, which must stay plain
        # words: anything quotient cannot resolve without running it fails here.
        quotient-forms = quotient.lib.checkFormFamily {
          inherit pkgs;
          family = forms;
        };
      };
    };
  in {
    packages = forAll (system: (perSystem system).packages);
    devShells = forAll (system: (perSystem system).devShells);
    checks = forAll (system: (perSystem system).checks);
  };
}
