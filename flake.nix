{
  description = "Declarative Nix bootstrap generator and vendor adapters for ephemeral remote AI coding agent Linux VMs";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };
    systems.url = "github:nix-systems/default";
    agent-harness-specs = {
      url = "github:nhooey/agent-harness-specs";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-parts.follows = "flake-parts";
        systems.follows = "systems";
      };
    };
  };

  outputs =
    inputs@{
      agent-harness-specs,
      flake-parts,
      nixpkgs,
      ...
    }:
    let
      bootstrapLib = import ./lib {
        inherit (nixpkgs) lib;
        harnessSpecsRegistry = agent-harness-specs.lib.registry;
      };
    in
    flake-parts.lib.mkFlake { inherit inputs; } {
      systems = import inputs.systems;

      imports = [
        inputs.flake-parts.flakeModules.partitions
      ];

      partitionedAttrs = {
        checks = "dev";
        devShells = "dev";
        formatter = "dev";
      };

      partitions.dev = {
        extraInputsFlake = ./dev;
        module = {
          imports = [
            ./dev/flake-module.nix
          ];
        };
      };

      flake.lib = bootstrapLib;

      perSystem =
        {
          pkgs,
          ...
        }:
        let
          bootstrapGeneric = bootstrapLib.mkRemoteNixBootstrap {
            inherit pkgs;
          };
          bootstrapAntigravity = bootstrapLib.mkAntigravitySetup {
            inherit pkgs;
          };
          antigravityEnvJson = bootstrapLib.mkAntigravityEnvironmentJson {
            inherit pkgs;
          };
          bootstrapClaudeCode = bootstrapLib.mkClaudeCodeCloudSetup {
            inherit pkgs;
          };
          claudeSessionStart = bootstrapLib.mkClaudeCodeSessionStartHook {
            inherit pkgs;
          };
          claudeSettingsJson = bootstrapLib.mkClaudeCodeSettingsJson {
            inherit pkgs;
          };
          cachixWatchExecGeneric = bootstrapLib.mkCachixWatchExec {
            inherit pkgs;
          };
          cachixPostBuildHookGeneric = bootstrapLib.mkCachixPostBuildHook {
            inherit pkgs;
          };
        in
        {
          packages = {
            default = bootstrapGeneric;
            remote-nix-bootstrap = bootstrapGeneric;
            bootstrap-generic = bootstrapGeneric;
            bootstrap-antigravity = bootstrapAntigravity;
            antigravity-setup = bootstrapAntigravity;
            antigravity-environment-json = antigravityEnvJson;
            bootstrap-claude-code = bootstrapClaudeCode;
            claude-code-session-start = claudeSessionStart;
            claude-code-settings-json = claudeSettingsJson;
            cachix-watch-exec = cachixWatchExecGeneric;
            cachix-post-build-hook = cachixPostBuildHookGeneric;
          };
        };
    };
}
