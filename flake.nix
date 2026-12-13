{
  description = "Declarative Nix bootstrap generator and vendor adapters for ephemeral remote AI coding agent Linux VMs";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };
    systems.url = "github:nix-systems/default";
    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    inputs@{
      flake-parts,
      nixpkgs,
      ...
    }:
    let
      bootstrapLib = import ./lib { inherit (nixpkgs) lib; };
    in
    flake-parts.lib.mkFlake { inherit inputs; } {
      systems = import inputs.systems;
      imports = [
        inputs.treefmt-nix.flakeModule
      ];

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
          bootstrapCustom = bootstrapLib.mkRemoteNixBootstrap {
            inherit pkgs;
            name = "remote-nix-bootstrap-custom.sh";
            extraSubstituters = [ "https://cache.example.org" ];
            extraTrustedPublicKeys = [ "cache.example.org-1:AAAA=" ];
            maxJobs = 2;
            cores = 2;
            extraConfig = [ "fallback = true" ];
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
          };

          checks = {
            no-inline-nix-files = pkgs.runCommand "check-no-inline-nix-files" {
              nativeBuildInputs = [ pkgs.python3 ];
            } "python3 ${./scripts/check-no-inline-nix-files.py} ${./.} && touch $out";

            shellcheck = pkgs.runCommand "check-shellcheck" { nativeBuildInputs = [ pkgs.shellcheck ]; } ''
              shellcheck -s sh ${bootstrapGeneric} ${bootstrapCustom} ${bootstrapAntigravity} ${bootstrapClaudeCode} ${claudeSessionStart}
              touch "$out"
            '';

            json-validate = pkgs.runCommand "check-json-validate" { nativeBuildInputs = [ pkgs.jq ]; } ''
              jq -e . ${antigravityEnvJson} >/dev/null
              jq -e . ${claudeSettingsJson} >/dev/null
              touch "$out"
            '';

            bats =
              pkgs.runCommand "check-bats"
                {
                  nativeBuildInputs = [
                    pkgs.bats
                    pkgs.coreutils
                    pkgs.gnugrep
                    pkgs.jq
                  ];
                  BOOTSTRAP_GENERIC = bootstrapGeneric;
                  BOOTSTRAP_CUSTOM = bootstrapCustom;
                  BOOTSTRAP_ANTIGRAVITY = bootstrapAntigravity;
                  ANTIGRAVITY_ENV_JSON = antigravityEnvJson;
                  BOOTSTRAP_CLAUDE_CODE = bootstrapClaudeCode;
                  CLAUDE_SESSION_START = claudeSessionStart;
                  CLAUDE_SETTINGS_JSON = claudeSettingsJson;
                }
                ''
                  bash ${./scripts/run-tests.sh} ${./tests}
                  touch "$out"
                '';
          };

          devShells.default = pkgs.mkShell {
            packages = [
              pkgs.bats
              pkgs.jq
              pkgs.python3
              pkgs.shellcheck
              pkgs.shfmt
            ];
          };

          treefmt = {
            projectRootFile = "flake.nix";
            programs = {
              nixfmt.enable = true;
              prettier.enable = true;
              shellcheck.enable = true;
              shfmt = {
                enable = true;
                indent_size = 2;
              };
            };
          };
        };
    };
}
