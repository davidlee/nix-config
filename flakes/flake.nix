{
  description = "machine songs";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    nixpkgs-home.url = "github:nixos/nixpkgs/nixos-unstable";
    stable.url = "github:nixos/nixpkgs/nixos-24.11";

    # Jailed agents (formerly `pub`). Follows-anchor for panopticon/satan/
    # satan-attrd's (nested) `pub` inputs, so they share this one copy
    # instead of vendoring their own. Also consumed directly by
    # overlays/agents.nix, which every system and home evaluation applies.
    #
    # Locked from GitHub, like `emacs`; the justfile's read-only recipes build
    # from the in-tree checkout (tree_override), so an agents/ edit lands
    # without push + `nix flake update agents`.
    agents.url = "github:davidlee/nix-config?dir=flakes/agents";

    # Agent CLIs (codex, claude, gemini, ...). Follows agents' pin, so host
    # and every project jail share one agent version: bump it in agents
    # (`nix flake update llm-agents`), then `nix flake update agents` here.
    # agents keeps llm-agents off our nixpkgs so the numtide binary cache
    # (cache.numtide.com) applies. Injected via overlays/agents.nix.
    llm-agents.follows = "agents/llm-agents";

    home-manager = {
      url = "github:nix-community/home-manager/master";
      inputs.nixpkgs.follows = "nixpkgs-home";
    };

    darwin = {
      url = "github:LnL7/nix-darwin";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # helix = {
    #   url = "github:helix-editor/helix/master";
    #   inputs.nixpkgs.follows = "nixpkgs";
    # };

    # Wrapped Emacs (the manual package list), shared with the ~/.config/emacs and
    # satan devshells — one derivation, one set of pins (its own nixpkgs and
    # overlay). GitHub for portability: darwin has no /home/david. The
    # justfile's read-only recipes override it with the in-tree checkout, so
    # an emacs.nix edit lands without a push.
    emacs = {
      url = "github:davidlee/nix-config?dir=flakes/emacs";
      inputs = {
        # Override the upstream flake's moving tarball with a revision-locked fetch.
        emacs-overlay.url = "github:nix-community/emacs-overlay";
        # Root-level so dev-checkouts can override it with ~/dev/emskin.
        emskin.follows = "emskin";
        # Root-level so the module and the elisp share one pin.
        ewm.follows = "ewm";
        # Root-level so the elisp, extension and host share one pin.
        foxmacs.follows = "foxmacs";
      };
    };

    # Nested Wayland compositor for Emacs: its elisp and binary reach homes
    # through the emacs input. Own pins, like emacs: not following nixpkgs.
    emskin.url = "github:davidlee/emskin";

    # Emacs Wayland Manager: Emacs as the compositor. One pin for both halves:
    # its NixOS module here (features/compositor.nix) and its elisp + module
    # in the emacs package list (through the emacs input).
    ewm = {
      url = "git+https://codeberg.org/ezemtsov/ewm";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Firefox control from Emacs under EWM. One pin for its elisp (through the
    # emacs input) and its extension + native messaging host (features/compositor.nix).
    foxmacs = {
      url = "github:adisbladis/foxmacs";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # PrismML llama.cpp fork, for Bonsai's ternary formats. To bump: change the
    # release tag, `nix flake update llama-cpp-prism-src`, then re-derive
    # npmDepsHash in overlays/llama-prism.nix (the version comes from this ref).
    llama-cpp-prism-src = {
      url = "github:PrismML-Eng/llama.cpp/prism-b10754-2459f68";
      flake = false;
    };

    flake-parts.url = "github:hercules-ci/flake-parts";
    treefmt-nix.url = "github:numtide/treefmt-nix";

    ucodenix.url = "github:e-tho/ucodenix";
    # zig-overlay.url = "github:mitchellh/zig-overlay";
    # zls-overlay.url = "github:zigtools/zls";
    # bough.url = "git+ssh://git@github.com/davidlee/vk";

    neovim-nightly-overlay = {
      url = "github:nix-community/neovim-nightly-overlay";
      inputs.nixpkgs.follows = "nixpkgs-home";
    };

    # Developed in ~/dev checkouts (bin/dev-checkouts): declared and locked by
    # remote; read-only recipes override each with a present checkout.
    malebolge = {
      url = "github:davidlee/Malebolge";
      inputs.nixpkgs.follows = "nixpkgs-home";
    };

    panopticon = {
      url = "github:davidlee/panopticon";
      inputs.nixpkgs.follows = "nixpkgs-home";
    };

    bootvine = {
      url = "git+https://codeberg.org/wvhulle/bootvine";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Follows agents' pin, like llm-agents, so the host and every jail share one
    # zmux: bump it in agents (`nix flake update zmux`), then
    # `nix flake update agents` here. Not a dev checkout: every home takes its
    # overlay, and `just isolation` stubs those inputs.
    zmux.follows = "agents/zmux";

    satan = {
      url = "github:davidlee/satan";
      inputs = {
        nixpkgs.follows = "nixpkgs-home";
        agents.follows = "agents";
      };
    };

    satan-attrd = {
      url = "github:davidlee/satan-attrd";
      inputs = {
        nixpkgs.follows = "nixpkgs-home";
        spec-driver.inputs.pub.follows = "agents";
      };
    };

    screwtape = {
      url = "github:davidlee/screwtape";
      inputs = {
        nixpkgs.follows = "nixpkgs-home";
        home-manager.follows = "home-manager";
      };
    };

    goad.url = "github:davidlee/goad";

    # The quotient MCP server and its form builder (features/agents/quotient.nix).
    quotient = {
      url = "github:davidlee/quotient";
      inputs.nixpkgs.follows = "nixpkgs-home";
    };

    # postal's launcher (postal-launch, postal-run), which registers harness
    # starts with postal; Linux homes only (overlays/postal.nix). agents/ takes
    # no postal input.
    postal = {
      url = "github:davidlee/postal";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # The capsule's host-side perimeter as systemd units under dedicated uids
    # (nixosModules.capsule-perimeter, wired in features/virt/capsule.nix, which
    # also takes microvm.nix's host module through oubliette rather than locking
    # a second copy). The fleet is this host's declaration of its capsules — a
    # private consumer of oubliette's mkFleet at /srv/fleet (oubliette SL-004);
    # oubliette itself declares no target and arrives as the fleet's input. The
    # VMs are created imperatively with `microvm -c <slot> -f /srv/fleet`; this
    # input carries the host half only. Was github:davidlee/oubliette, and
    # before that github:davidlee/microvm-spike.
    #
    # No `follows` shim on the fleet's targets (doctrine, goad-walk): the
    # perimeter module evaluates each target's guest image, which reads the
    # target flake's `packages`, so a target that follows nixpkgs fails eval
    # (`attribute 'packages' missing`). Their revs are the fleet's lock.
    #
    # A dependency's nixConfig is ignored, so oubliette's
    # microvm.cachix.org substituter does not apply here. Only matters if this
    # config ever builds the VM.
    fleet = {
      url = "git+ssh://git@github.com/davidlee/oubliette-fleet";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    noctalia = {
      url = "github:noctalia-dev/noctalia";
      # track latest cached, not main
      # url = "github:noctalia-dev/noctalia/cachix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    umbriel = {
      url = "git+https://github.com/noctalia-dev/umbriel";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    claude-desktop.url = "github:aaddrick/claude-desktop-debian";

    mangowm = {
      url = "github:mangowm/mango";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # A window manager for river (features/compositor.nix): my fork of
    # codeberg.org/pkap/argen, to hack on. Its flake builds
    # x86_64-linux only.
    argen = {
      url = "git+https://codeberg.org/davlee/argen";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # A river WM in Common Lisp (features/compositor.nix). Taken for two
    # packages: `river`, the pinned river orrery is built against, which the
    # river session runs, so the two cannot drift (IMP-077); and `orrery-cli`,
    # the control socket's client.
    orrery = {
      url = "github:davidlee/orrery";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    lem = {
      url = "github:lem-project/lem";
      inputs = {
        # its own flake-parts pins a 2025 nixpkgs.lib that still uses `or` as an identifier
        nixpkgs.follows = "nixpkgs-home";
        flake-parts.follows = "flake-parts";
      };
    };

    niri = {
      url = "github:sodiboo/niri-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    vicinae.url = "github:vicinaehq/vicinae";

    elephant.url = "github:abenz1267/elephant";

    walker = {
      url = "github:abenz1267/walker";
      inputs.elephant.follows = "elephant";
    };

    antigravity = {
      url = "github:jacopone/antigravity-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    luciole.url = "github:noctalia-dev/luciole";
    strata.url = "github:lgse/strata";
    smolvm.url = "github:smol-machines/smolvm";
  };

  outputs = inputs @ {self, ...}:
    inputs.flake-parts.lib.mkFlake {inherit inputs;} (
      _: let
        linuxSystems = ["x86_64-linux" "aarch64-linux"];
      in {
        imports = [
          inputs.treefmt-nix.flakeModule
          ./overlays.nix
          ./hosts.nix # *Configurations, one per hosts/<host>/meta.nix
          ./workarounds/probes.nix # workaroundProbes: transient-breakage probes (workarounds/default.nix)
        ];

        systems = linuxSystems ++ ["aarch64-darwin"];

        perSystem = import ./perSystem.nix {inherit inputs;};

        flake = {
          templates = {
            dev-env = {
              path = ./_templates/dev-env;
              description = "A project's tools, for dev-envs: its jails, forms and shell";
            };
            minimal = {
              path = ./_templates/minimal;
              description = "A plain dev shell, as a flake and a shell.nix";
            };
            default = self.templates.dev-env;
          };
        }; # flake
      }
    );
}
