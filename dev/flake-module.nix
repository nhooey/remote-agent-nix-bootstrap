{
  inputs,
  self,
  ...
}:
{
  imports = [
    inputs.devshell.flakeModule
    inputs.treefmt-nix.flakeModule
    inputs.nix-dev-modules.flakeModules.default
  ];

  perSystem =
    {
      pkgs,
      system,
      ...
    }:
    let
      bootstrapLib = self.lib;
      bootstrapGeneric = self.packages.${system}.bootstrap-generic;
      bootstrapAntigravity = self.packages.${system}.bootstrap-antigravity;
      antigravityEnvJson = self.packages.${system}.antigravity-environment-json;
      bootstrapClaudeCode = self.packages.${system}.bootstrap-claude-code;
      claudeSessionStart = self.packages.${system}.claude-code-session-start;
      claudeSettingsJson = self.packages.${system}.claude-code-settings-json;
      cachixWatchExecGeneric = self.packages.${system}.cachix-watch-exec;
      cachixPostBuildHookGeneric = self.packages.${system}.cachix-post-build-hook;
      bootstrapCustom = bootstrapLib.mkRemoteNixBootstrap {
        inherit pkgs;
        name = "remote-nix-bootstrap-custom.sh";
        extraSubstituters = [ "https://cache.example.org" ];
        extraTrustedPublicKeys = [ "cache.example.org-1:AAAA=" ];
        maxJobs = 2;
        cores = 2;
        extraConfig = [ "fallback = true" ];
      };
      bootstrapCachix = bootstrapLib.mkAntigravitySetup {
        inherit pkgs;
        name = "remote-nix-bootstrap-cachix.sh";
        cachixCaches = [
          {
            name = "example";
            publicKey = "example.cachix.org-1:AAAA=";
          }
          {
            name = "extra";
            publicKey = "extra.cachix.org-1:BBBB=";
          }
        ];
        extraSubstituters = [ "https://cache.example.org" ];
        extraTrustedPublicKeys = [ "cache.example.org-1:CCCC=" ];
        postBuildHook = "/etc/nix/cachix-post-build-hook.sh";
      };
      cachixWatchExec = bootstrapLib.mkCachixWatchExec {
        inherit pkgs;
        cacheName = "example";
      };
      cachixPostBuildHook = bootstrapLib.mkCachixPostBuildHook {
        inherit pkgs;
        cacheName = "example";
      };
      fixtureRegistry = builtins.fromJSON (
        builtins.readFile ../tests/fixtures/custom-harness-registry.json
      );
      fixtureLib = bootstrapLib.mkLib fixtureRegistry;
      fixtureClaudeSettingsJson = fixtureLib.mkClaudeCodeSettingsJson {
        inherit pkgs;
      };
      vendorProfilesJson = pkgs.writeText "vendor-profiles.json" (
        builtins.toJSON bootstrapLib.vendorProfiles
      );
      fixtureVendorProfilesJson = pkgs.writeText "fixture-vendor-profiles.json" (
        builtins.toJSON fixtureLib.vendorProfiles
      );
      harnessSpecsEvalPassed = import ../tests/nix/harness-specs-eval.nix {
        inherit (pkgs) lib;
        inherit bootstrapLib fixtureRegistry;
      };
    in
    {
      nixDevModules = {
        analysisShell = {
          enable = true;
          name = "remote-agent-nix-bootstrap-analysis";
          languages = [ ];
        };

        treefmtPresets = {
          enable = true;
        };

        astGrepChecks = {
          enable = true;
          src = ../.;
        };
      };

      checks = {
        shellcheck = pkgs.runCommand "check-shellcheck" { nativeBuildInputs = [ pkgs.shellcheck ]; } ''
          shellcheck -s sh \
            ${bootstrapGeneric} \
            ${bootstrapCustom} \
            ${bootstrapCachix} \
            ${bootstrapAntigravity} \
            ${bootstrapClaudeCode} \
            ${claudeSessionStart} \
            ${cachixWatchExec} \
            ${cachixWatchExecGeneric} \
            ${cachixPostBuildHook} \
            ${cachixPostBuildHookGeneric}
          touch "$out"
        '';

        json-validate = pkgs.runCommand "check-json-validate" { nativeBuildInputs = [ pkgs.jq ]; } ''
          jq -e . ${antigravityEnvJson} >/dev/null
          jq -e . ${claudeSettingsJson} >/dev/null
          jq -e . ${fixtureClaudeSettingsJson} >/dev/null
          jq -e . ${vendorProfilesJson} >/dev/null
          jq -e . ${fixtureVendorProfilesJson} >/dev/null
          touch "$out"
        '';

        harness-specs-eval =
          assert harnessSpecsEvalPassed;
          pkgs.runCommand "check-harness-specs-eval" { } ''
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
              BOOTSTRAP_CACHIX = bootstrapCachix;
              BOOTSTRAP_ANTIGRAVITY = bootstrapAntigravity;
              ANTIGRAVITY_ENV_JSON = antigravityEnvJson;
              BOOTSTRAP_CLAUDE_CODE = bootstrapClaudeCode;
              CLAUDE_SESSION_START = claudeSessionStart;
              CLAUDE_SETTINGS_JSON = claudeSettingsJson;
              CACHIX_WATCH_EXEC = cachixWatchExec;
              CACHIX_WATCH_EXEC_GENERIC = cachixWatchExecGeneric;
              CACHIX_POST_BUILD_HOOK = cachixPostBuildHook;
              CACHIX_POST_BUILD_HOOK_GENERIC = cachixPostBuildHookGeneric;
              HARNESS_SPECS_REGISTRY_JSON = inputs.agent-harness-specs.lib.registryJsonPath;
              VENDOR_PROFILES_JSON = vendorProfilesJson;
              FIXTURE_CLAUDE_SETTINGS_JSON = fixtureClaudeSettingsJson;
              FIXTURE_VENDOR_PROFILES_JSON = fixtureVendorProfilesJson;
            }
            ''
              bash ${../scripts/run-tests.sh} ${../tests}
              touch "$out"
            '';
      };

      devshells.default = {
        name = "remote-agent-nix-bootstrap-dev";
        motd = "Entered remote-agent-nix-bootstrap-dev (run 'menu' for commands).";
        commands = [
          # dev
          {
            category = "dev";
            name = "check";
            help = "Run all flake checks";
            command = "nix flake check";
          }
          {
            category = "dev";
            name = "fmt";
            help = "Format the repository";
            command = "nix fmt";
          }
        ];
        packages = [
          pkgs.bats
          pkgs.jq
          pkgs.shellcheck
          pkgs.shfmt
        ];
      };
    };
}
