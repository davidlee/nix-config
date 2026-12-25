# Host factories. Every directory under ./hosts with a meta.nix is a host;
# meta.nix is plain data, validated by ./host-meta.nix before anything else
# is resolved, so a bad one fails every evaluation, naming the file.
#
# `home` adds a standalone home-manager config,
# homeConfigurations."<username>@<hostname>", from hosts/<host>/home.nix, on
# either kind (DEC-017).
#
# Each host's entry point is hosts/<host>/config.nix. Each host's features
# are resolved once (./features.nix) and every factory for that host gets the
# same selection: the modules the feature tree projects for the factory's
# class are appended to its `modules`. See README § Features.
#
# The rule (DEC-016): a factory supplies host identity (`args`) plus one
# injected module; the evaluator builds pkgs. Local package fixes are modules
# beside their consumer. `stable` (nixos-24.11) is a module argument, not a
# specialArg and not a pkgs attribute: callPackage would feed a `pkgs.stable`
# to every `stable ? …` default (mem.fact.nix.callpackage-autoargs).
#
# `coverage` holds ADR-005 targets: configurations that select a feature no
# switchable host selects, or the NixOS base (`base@aarch64-linux`) or home
# base (`home@aarch64-linux`) alone, so `just coverage` proves they still
# evaluate. They are off every switch path and outside `just drvs`.
{
  inputs,
  self,
  config,
  ...
}: let
  inherit (inputs.nixpkgs) lib;

  username = "david";
  resolve = import ./features.nix lib;
  tree = import ./features {inherit lib;};
  # system -> overlay. See ./overlays/agents.nix.
  agentsOverlay = import ./overlays/agents.nix {inherit inputs;};
  agentsHostOverlay = import ./overlays/agents-host.nix {inherit inputs;};
  postalOverlay = import ./overlays/postal.nix {inherit inputs;};
  linuxSystems = lib.filter (lib.hasSuffix "-linux") config.systems;

  validate = import ./host-meta.nix lib;
  # deepSeq: reading any host validates them all.
  hosts = let
    metas = lib.mapAttrs (name: _: validate "hosts/${name}/meta.nix" (import ./hosts/${name}/meta.nix)) (
      lib.filterAttrs (name: type: type == "directory" && builtins.pathExists ./hosts/${name}/meta.nix)
      (builtins.readDir ./hosts)
    );
  in
    builtins.deepSeq metas metas;
  hostsOf = kind: lib.filterAttrs (_: meta: meta.kind == kind) hosts;

  # The evaluations a host has, i.e. the classes a feature may land in:
  # its kind (which names its system class), plus homeManager with a home.
  classesOf = meta: [meta.kind] ++ lib.optional meta.home "homeManager";

  # extra: outer modules beyond the host's own features.nix.
  select = hostname: meta: extra: let
    host = ./hosts/${hostname}/features.nix;
  in
    resolve {
      inherit tree;
      classes = classesOf meta;
      inherit (meta) system;
      modules = lib.optional (builtins.pathExists host) host ++ extra;
    };

  # One resolution per host, shared by all its factories, so a failed check
  # stops a home-only build as well as a system one.
  selections = lib.mapAttrs (hostname: meta: select hostname meta []) hosts;

  # Host identity: specialArgs (system evaluations), extraSpecialArgs (home).
  args = hostname: {inherit inputs username hostname;};

  stableModule = system: {
    _module.args.stable = import inputs.stable {
      inherit system;
      config.allowUnfree = true;
    };
  };

  # Injected into system evaluations.
  platformModule = meta: {
    nixpkgs.hostPlatform = meta.system;
    nixpkgs.overlays = [inputs.zmux.overlays.default];
    imports = [(stableModule meta.system)];
  };

  mkNixos = hostname: meta: selection:
    lib.nixosSystem {
      specialArgs = args hostname;
      modules =
        [
          ./hosts/${hostname}/config.nix
          (platformModule meta)
        ]
        ++ selection.modules.nixos;
    };

  # Injected into home evaluations. Home Manager re-imports nixpkgs from
  # config.nixpkgs, putting module overlays before pkgs.overlays; this list
  # keeps the order the factory-built pkgs had.
  homeModule = system: {
    nixpkgs.config.allowUnfree = true;
    nixpkgs.overlays = [
      inputs.lem.overlays.default
      inputs.claude-desktop.overlays.default
      inputs.llm-agents.overlays.shared-nixpkgs
      inputs.zmux.overlays.default
      (agentsHostOverlay system) # after llm-agents: replaces its hcom
      (postalOverlay system) # postal-launcher, where postal builds it
    ];
    imports = [(stableModule system)];
  };

  # Bare import, not legacyPackages: that carries nixpkgs' flake-only lib
  # overlay, which Home Manager would inherit (RV-009 F-6).
  mkHome = hostname: {system, ...}: selection:
    inputs.home-manager.lib.homeManagerConfiguration {
      pkgs = import inputs.nixpkgs-home {inherit system;};
      modules =
        [
          (homeModule system)
          ./hosts/${hostname}/home.nix
        ]
        ++ selection.modules.homeManager;
      extraSpecialArgs = args hostname;
    };

  # No pkgs: nix-darwin builds them from nixpkgs.source (darwin follows our
  # nixpkgs), so module overlays reach module pkgs (ISS-004).
  mkDarwin = hostname: meta: selection:
    inputs.darwin.lib.darwinSystem {
      specialArgs = args hostname;
      modules =
        [
          {system.configurationRevision = self.rev or self.dirtyRev or null;}
          ./hosts/${hostname}/config.nix
          (platformModule meta)
        ]
        ++ selection.modules.darwin;
    };

  # Applies a factory to each host, with that host's shared selection.
  configure = mk: lib.mapAttrs (hostname: meta: mk hostname meta selections.${hostname});

  homes =
    lib.mapAttrs' (hostname: lib.nameValuePair "${username}@${hostname}")
    (configure mkHome (lib.filterAttrs (_: meta: meta.home) hosts));

  nixosConfigurations = configure mkNixos (hostsOf "nixos");
  darwinConfigurations = configure mkDarwin (hostsOf "darwin");

  # The home base and Linux layer alone on aarch64-linux (DEC-034): proves
  # they evaluate headless and off x86, with no host, feature or identity.
  # Evaluated by `just coverage` and `just isolation`; builds nothing.
  homeBase = inputs.home-manager.lib.homeManagerConfiguration {
    pkgs = import inputs.nixpkgs-home {system = "aarch64-linux";};
    modules = [
      (homeModule "aarch64-linux")
      ./modules/home/linux
      {
        home = {
          inherit username;
          homeDirectory = "/home/${username}";
          stateVersion = "24.11";
        };
      }
    ];
    extraSpecialArgs = args "home-base";
  };

  # Bare `david`: transitional alias for the pre-factory key. Drop once
  # nothing calls `.#david`.
  homeConfigurations = homes // {${username} = homes."${username}@Sleipnir";};

  # Evaluation-only checks on the factories (DEC-016). Each failure throws
  # its own message. The probe reads the `pkgs` argument modules actually
  # receive, so a leftover specialArgs.pkgs fails it (RV-009 F-3).
  factoryChecks = let
    probe = c:
      (c.extendModules {
        modules = [
          ({pkgs, ...}: {
            nixpkgs.overlays = [(_: _: {factoryProbe = true;})];
            assertions = [
              {
                assertion = pkgs.factoryProbe or false;
                message = "darwin module overlays do not reach module pkgs (ISS-004)";
              }
            ];
          })
        ];
      }).system.drvPath;
    expect = what: ok: ok || throw "checks.factories: ${what}";
    # The user-bin PATH (modules/user-bin-path.nix): Doctrine's install
    # directory leads, ahead of ~/.local/bin (DEC-107).
    doctrineBin = "$HOME/${(import ./agents/doctrine.nix).installBinDir}";
    sleipnirPath = nixosConfigurations.Sleipnir.config.environment.sessionVariables.PATH;
    # What dev.env (agents/dev-env.nix) sets in a home: the variable and its package together.
    devEnvOf = c: {
      wrapper = c.config.home.sessionVariables.RUSTC_WRAPPER or null;
      server = c.config.home.sessionVariables.SCCACHE_SERVER_UDS or null;
      sccache = lib.any (p: lib.getName p == "sccache") c.config.home.packages;
    };
    hasPostal = c: lib.any (p: lib.getName p == "postal-launcher") c.config.home.packages;
    withDevEnv = {
      wrapper = "sccache";
      sccache = true;
    };
    # Linux, where jails run: a unix socket no jail binds, not TCP loopback,
    # which every networked jail shares. darwin has no jails and no
    # XDG_RUNTIME_DIR, so sccache keeps its default.
    devEnvFor = {
      Sleipnir = withDevEnv // {server = "\${XDG_RUNTIME_DIR}/sccache.sock";};
      Draupnir = withDevEnv // {server = null;};
    };
    # Emacs carries EWM only where compositor.ewm is selected, and the EWM
    # session runs the home's Emacs: one build per host (IMP-076).
    emacsBuilds = inputs.emacs.packages.${hosts.Sleipnir.system};
    homeEmacs = c: c.config.services.emacs.package.outPath;
    # Firefox carries foxmacs only there too: it works only under EWM.
    foxmacsParts = c: {
      extension = lib.any (p: p.addonId == "foxmacs@blad.is") c.config.programs.firefox.globalExtensions;
      host = lib.any (p: lib.getName p == "foxmacs-host") c.config.programs.firefox.nativeMessagingHosts;
    };
    withEwm = select "Sleipnir" hosts.Sleipnir [{feature.compositor.ewm.enable = lib.mkForce true;}];
    classes = map (meta: classesOf (validate "checks.factories" ({system = "x86_64-linux";} // meta))) [
      {kind = "nixos";}
      {
        kind = "nixos";
        home = true;
      }
      {kind = "darwin";}
      {
        kind = "darwin";
        home = true;
      }
    ];
  in
    map probe (lib.attrValues darwinConfigurations)
    ++ [
      (expect "no darwinConfigurations.Draupnir" (darwinConfigurations ? Draupnir))
      (expect "classesOf over kind x home: ${builtins.toJSON classes}"
        (classes == [["nixos"] ["nixos" "homeManager"] ["darwin"] ["darwin" "homeManager"]]))
      (expect "no homeConfigurations.\"${username}@Draupnir\"" (homeConfigurations ? "${username}@Draupnir"))
      (expect "Sleipnir's sessionVariables.PATH does not start with ${doctrineBin} ahead of $HOME/.local/bin (modules/user-bin-path.nix): ${sleipnirPath}"
        (lib.hasPrefix "${doctrineBin}:" sleipnirPath && lib.hasInfix ":$HOME/.local/bin:" sleipnirPath))
      (expect "Sleipnir's home Emacs is not the EWM-less build (emacs/flake.nix)"
        (homeEmacs homeConfigurations."${username}@Sleipnir" == emacsBuilds.emacs.outPath))
      (expect "with compositor.ewm, Sleipnir's home Emacs is not the EWM build (emacs/flake.nix)"
        (homeEmacs (mkHome "Sleipnir" hosts.Sleipnir withEwm) == emacsBuilds.emacs-ewm.outPath))
      (expect "with compositor.ewm, the EWM session does not run the home's Emacs"
        ((mkNixos "Sleipnir" hosts.Sleipnir withEwm).config.programs.ewm.emacsPackage.outPath == emacsBuilds.emacs-ewm.outPath))
      (expect "Sleipnir's Firefox carries foxmacs without compositor.ewm (features/compositor.nix)"
        (foxmacsParts homeConfigurations."${username}@Sleipnir"
          == {
            extension = false;
            host = false;
          }))
      (expect "with compositor.ewm, Sleipnir's Firefox does not carry foxmacs (features/compositor.nix)"
        (foxmacsParts (mkHome "Sleipnir" hosts.Sleipnir withEwm)
          == {
            extension = true;
            host = true;
          }))
      (expect "Sleipnir's Firefox does not carry the panopticon extension (features/attention/behaviour.nix)"
        (lib.any (p: p.addonId == "panopticon-firefox@panopticon.local")
          homeConfigurations."${username}@Sleipnir".config.programs.firefox.globalExtensions))
      # postal's launcher: Linux homes carry it; darwin's overlay output has no
      # attribute at all, checked by presence, since a home never forces it
      # (postal SL-004, RV-026 F-2).
      (expect "Sleipnir's home does not carry postal-launcher (overlays/postal.nix, features/terminal.nix)"
        (hasPostal homeConfigurations."${username}@Sleipnir"))
      (expect "Draupnir's home carries postal-launcher, which postal builds for Linux only"
        (!hasPostal homeConfigurations."${username}@Draupnir"))
      (expect "the x86_64-linux postal overlay has no postal-launcher"
        (postalOverlay "x86_64-linux" {} {} ? postal-launcher))
      (expect "the aarch64-darwin postal overlay has a postal-launcher attribute: guard on the package, not the system"
        (!(postalOverlay "aarch64-darwin" {} {} ? postal-launcher)))
    ]
    ++ map (host: let
      got = devEnvOf homeConfigurations."${username}@${host}";
    in
      expect "${host}'s home does not carry dev.env as expected: ${builtins.toJSON got}" (got == devEnvFor.${host})) (lib.attrNames devEnvFor)
    ++ [
      (expect "the home base (home@aarch64-linux) carries dev.env: ${builtins.toJSON (devEnvOf homeBase)}"
        (devEnvOf homeBase
          == {
            wrapper = null;
            server = null;
            sccache = false;
          }))
    ]
    ++ lib.mapAttrsToList (name: c: expect "${name}: pkgs.zmx is not the zmux wrapper" (c.pkgs ? zmx-unwrapped))
    (nixosConfigurations // darwinConfigurations // homeConfigurations // {"home base" = homeBase;});
in {
  perSystem = {pkgs, ...}: {
    checks.factories = builtins.deepSeq factoryChecks (pkgs.runCommand "factories" {} "touch $out");
  };

  flake = {
    # Overlaid full nixpkgs, so the `agents` registry alias
    # (modules/nixos/nix.nix) resolves `nix shell agents#codex` etc. to the
    # llm-agents builds. Everything else under agents#… still works — this
    # is a superset of nixpkgs.
    legacyPackages = lib.genAttrs linuxSystems (system:
      import inputs.nixpkgs {
        inherit system;
        config.allowUnfree = true;
        overlays = [(agentsOverlay system)];
      });

    # Every llm-agents CLI, surfaced as this flake's own packages so the
    # `agents` registry alias resolves `nix shell agents#<any>` (amp, droid,
    # goose-cli, grok, …) — the full roster, not just the curated overlay
    # set. Kept OUT of the overlay on purpose: ~200 names, many colliding
    # with real nixpkgs attrs (dolt, code, handy, omp, but, ck), so
    # blanket-injecting would shadow them system-wide. tryEval guards attrs
    # that throw on eval; drop non-derivations (buildNpmPackage, hooks,
    # default, …).
    packages = let
      keep = n: v: n != "default" && (builtins.tryEval (lib.isDerivation v)).value or false;
    in
      lib.genAttrs linuxSystems (system: lib.filterAttrs keep inputs.llm-agents.packages.${system});

    inherit nixosConfigurations darwinConfigurations homeConfigurations;

    coverage = let
      # Every feature Sleipnir leaves off, with its prerequisites, and not
      # Sleipnir's own selection (ADR-005 D3): turning a feature off needs no
      # edit here. A feature exclusive with another has its own target below
      # and is left out, so no choice of Sleipnir's can make the two meet.
      # rocm evaluates the rocmSupport closure; builds nothing (ADR-005 D5).
      ownTarget = ["virt.podman"];
      off = resolve {
        inherit tree;
        inherit (hosts.Sleipnir) system;
        classes = classesOf hosts.Sleipnir;
        modules =
          map (p: lib.setAttrByPath (["feature"] ++ lib.splitString "." p ++ ["enable"]) true)
          (lib.subtractLists ownTarget selections.Sleipnir.off);
      };
    in {
      "Sleipnir+off" = mkNixos "Sleipnir" hosts.Sleipnir off;
      "${username}@Sleipnir+off" = mkHome "Sleipnir" hosts.Sleipnir off;

      # docker off: the two are exclusive (DEC-022). mkForce, so no choice of
      # Sleipnir's, plain or profile mkDefault, can break the target.
      "Sleipnir+podman" = mkNixos "Sleipnir" hosts.Sleipnir (select "Sleipnir" hosts.Sleipnir [
        {
          feature.virt.podman.enable = lib.mkForce true;
          feature.virt.docker.enable = lib.mkForce false;
        }
      ]);

      # The NixOS base alone on aarch64-linux (DEC-027): proves it evaluates
      # headless and off x86, with no host, feature or machine config. Builds nothing.
      "base@aarch64-linux" = lib.nixosSystem {
        specialArgs = args "base";
        modules = [
          ./modules/nixos
          (platformModule {system = "aarch64-linux";})
          {
            system.stateVersion = "24.11";
            fileSystems."/" = {
              device = "/dev/disk/by-label/nixos";
              fsType = "ext4";
            };
          }
        ];
      };

      "home@aarch64-linux" = homeBase;
    };
  };
}
