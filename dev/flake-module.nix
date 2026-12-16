{
  inputs,
  self,
  ...
}:
{
  imports = [
    inputs.treefmt-nix.flakeModule
  ];

  perSystem =
    {
      pkgs,
      self',
      ...
    }:
    let
      bootstrapLib = self.lib;
      bootstrapGeneric = self'.packages.bootstrap-generic;
      bootstrapCustom = bootstrapLib.mkRemoteNixBootstrap {
        inherit pkgs;
        name = "remote-nix-bootstrap-custom.sh";
        extraSubstituters = [ "https://cache.example.org" ];
        extraTrustedPublicKeys = [ "cache.example.org-1:AAAA=" ];
        maxJobs = 2;
        cores = 2;
        extraConfig = [ "fallback = true" ];
      };
      bootstrapAntigravity = self'.packages.bootstrap-antigravity;
      antigravityEnvJson = self'.packages.antigravity-environment-json;
      bootstrapClaudeCode = self'.packages.bootstrap-claude-code;
      claudeSessionStart = self'.packages.claude-code-session-start;
      claudeSettingsJson = self'.packages.claude-code-settings-json;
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
      cachixWatchExecGeneric = self'.packages.cachix-watch-exec;
      cachixPostBuildHook = bootstrapLib.mkCachixPostBuildHook {
        inherit pkgs;
        cacheName = "example";
      };
      cachixPostBuildHookGeneric = self'.packages.cachix-post-build-hook;
    in
    {
      checks = {
        no-inline-nix-files = pkgs.runCommand "check-no-inline-nix-files" {
          nativeBuildInputs = [ pkgs.python3 ];
        } "python3 ${../scripts/check-no-inline-nix-files.py} ${self} && touch $out";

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
            }
            ''
              bash ${../scripts/run-tests.sh} ${../tests}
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
          shellcheck = {
            enable = true;
            excludes = [ ".envrc" ];
          };
          shfmt = {
            enable = true;
            indent_size = 2;
          };
        };
        settings.global.excludes = [
          ".agents/**"
          ".claude/**"
        ];
      };
    };
}
