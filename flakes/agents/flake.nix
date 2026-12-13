{
  description = "Public flakes — stable exports for external consumers";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
    jail-nix.url = "sourcehut:~alexdavid/jail.nix";
    # The one agent pin for every consumer. Deliberately NOT following
    # nixpkgs, so the numtide binary cache (cache.numtide.com) applies.
    llm-agents.url = "github:numtide/llm-agents.nix";
    # The zmx wrapper every jail carries. A package, not an overlay: dev-envs
    # hands mkJailedAgents its own pkgs, which an overlay here would not reach.
    # Tracks main: the lock is the pin, and the host follows it.
    zmux = {
      url = "github:davidlee/zmux";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = {
    nixpkgs,
    flake-utils,
    jail-nix,
    llm-agents,
    zmux,
    ...
  }:
    flake-utils.lib.eachDefaultSystem (system: let
      pkgs = import nixpkgs {
        inherit system;
        config.allowUnfree = true;
      };

      # `llm-agents` defaults to this flake's own pin; pass one only to diverge.
      mkJailedAgents = args:
        import ./jailed-agents.nix ({
            inherit pkgs jail-nix llm-agents;
            inherit (zmux.packages.${system}) zmx zmx-new;
            zmxHarness = "${zmux}/harness";
            # The hcom a jail made with `hcom = true` runs its agent through
            # (SL-001); a caller may override it (the tests pass a fake).
            hcomPackage = packages.hcom;
          }
          // args);

      # Ready-made nixpkgs overlay injecting the unjailed agent CLIs under
      # their short names (codex, claude, gemini, ...). Consumers apply it
      # to their own nixpkgs so `pkgs.codex` is the llm-agents build:
      #   overlays = [ (agents.lib.${system}.agentsOverlay {}) ];
      # `agents` narrows which names to inject; other args (e.g. a diverging
      # `llm-agents`) pass through to mkJailedAgents.
      agentsOverlay = args @ {
        agents ? null, # null => every agentsByName entry
        ...
      }: _final: _prev: let
        byName = (mkJailedAgents (builtins.removeAttrs args ["agents"])).agentsByName;
        names =
          if agents == null
          then builtins.attrNames byName
          else agents;
      in
        pkgs.lib.genAttrs names (n: byName.${n});

      # Bound once so checks can build the same derivations packages exports.
      packages = {
        # packages.helium = pkgs.callPackage ./helium.nix {};
        zerostack = pkgs.callPackage ./zerostack.nix {};
        dirge = pkgs.callPackage ./dirge.nix {};
        hcom = pkgs.callPackage ./hcom.nix {};
        hcom-env = pkgs.callPackage ./hcom-env.nix {};
        hcom-run = pkgs.callPackage ./hcom-run.nix {
          inherit (packages) hcom hcom-env;
        };
      };
    in {
      lib = {inherit mkJailedAgents agentsOverlay;};

      checks = pkgs.lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
        jailed-agents = import ./jailed-agents-test.nix {
          inherit pkgs jail-nix;
        };
        quotient-relay = import ./quotient-relay-test.nix {
          inherit pkgs jail-nix;
        };
        zmx-state-relay = import ./zmx-state-relay-test.nix {
          inherit pkgs jail-nix;
        };
        # hcom-env and hcom-run: the behaviour tests, against the packaged
        # scripts (hcom-run built with a fake hcom).
        inherit
          (import ./hcom-tools-test.nix {
            inherit pkgs;
            inherit (zmux.packages.${system}) zmx-new;
            inherit (packages) hcom-env;
          })
          hcom-env
          hcom-run
          ;
        # pi-zmx loads in every jail, and only conforms through the wrapper.
        jail-zmx-is-wrapper = let
          base = pkgs.buildEnv {
            name = "jail-common-pkgs";
            paths = (mkJailedAgents {}).commonPkgs;
          };
        in
          pkgs.runCommand "jail-zmx-is-wrapper" {} ''
            grep -Fq 'zmx with opinions' ${base}/bin/zmx
            touch "$out"
          '';
      };

      # Not under `checks`: `nix flake check` evaluates purely, where this
      # test refuses to run. `just test` builds it with --impure.
      impureChecks = pkgs.lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
        jailed-agents-env = import ./jailed-agents-env-test.nix {
          inherit pkgs jail-nix;
        };
      };

      # Real jails for script tests to launch: bwrap needs user namespaces, which
      # a check's sandbox lacks. `just test` runs agents/outer-git-test.
      testJails = pkgs.lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux (let
        jailLib = mkJailedAgents {};

        # The hcom-probe jail's fakes (SL-001 PHASE-06 EX-3, EX-4). The agent
        # reports where it runs and what the enrolment fragment did, and the
        # hcom prints the argv the dispatcher gave it, then runs the agent the
        # way hcom's `--run-here` would (args after the first `--`).
        fakeClaude = pkgs.writeShellScriptBin "claude" ''
          printf 'pidns=%s\n' "$(${pkgs.coreutils}/bin/readlink /proc/self/ns/pid 2>/dev/null || :)"
          printf 'userns=%s\n' "$(${pkgs.coreutils}/bin/readlink /proc/self/ns/user 2>/dev/null || :)"
          printf 'hcom_dir=%s\n' "''${HCOM_DIR-}"
          printf 'hcom_tag=%s\n' "''${HCOM_TAG-}"
          printf 'entry_marker=%s\n' "''${JAIL_HCOM_ENTRY-unset}"
          printf 'args=%s\n' "$*"
          if [ -n "''${HCOM_DIR:-}" ]; then
            if : >>"''${HCOM_DIR}/config.toml" 2>/dev/null; then
              printf 'toml_write=ok\n'
            else
              printf 'toml_write=denied\n'
            fi
            if : >"''${HCOM_DIR}/probe-file" 2>/dev/null; then
              printf 'dir_write=ok\n'
            else
              printf 'dir_write=denied\n'
            fi
          fi
        '';
        fakeHcom = pkgs.writeShellScriptBin "hcom" ''
          printf 'via_hcom=%s\n' "$*"
          while [ "$#" -gt 0 ] && [ "$1" != -- ]; do shift; done
          if [ "$#" -gt 0 ]; then shift; fi
          exec claude "$@"
        '';
        # Every llm-agents name the maker resolves, as jailed-agents-test.nix
        # builds them, with claude reporting instead of exiting quietly.
        fakeAgent = name:
          pkgs.writeShellScriptBin name ''
            exit 0
          '';
        fakeAgents = {
          packages.${system} = {
            pi = fakeAgent "pi";
            crush = fakeAgent "crush";
            opencode = fakeAgent "opencode";
            claude-code = fakeClaude;
            codex = fakeAgent "codex";
            gemini-cli = fakeAgent "gemini";
            eca = fakeAgent "eca";
          };
        };
        hcomLib = mkJailedAgents {
          hcomPackage = fakeHcom;
          llm-agents = fakeAgents;
        };
      in {
        outer-git = jailLib.makeJailedAgent {
          name = "outer-git-probe";
          agent = pkgs.bashInteractive;
          profile = "offline";
          sandboxGitIdentity = true; # as the specDev jails
          hostDoctrine = false;
          extraOptions = [
            (jailLib.outerGit jailLib.combinators {
              gitDir = ".cfg";
              parent = "/workspace";
            })
          ];
        };
        # A real jail with the hcom option, for agents/hcom-jail-test: no
        # gateway, so the launcher is the bin and the dispatcher its entry.
        hcom-probe = hcomLib.makeJailedClaude {
          name = "hcom-probe";
          profile = "offline";
          hostDoctrine = false;
          ephemeralHome = true;
          hcom = true;
        };
      });

      inherit packages;
    });
}
