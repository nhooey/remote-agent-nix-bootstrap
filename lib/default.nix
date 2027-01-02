{ lib, harnessSpecsRegistry }:
let
  harnessSpecsLib = import ./harness-specs.nix { inherit lib; };

  mkLib =
    registry:
    let
      vendorProfiles = harnessSpecsLib.deriveVendorProfiles registry;
      antigravityProfile = vendorProfiles.antigravity;
      claudeCodeProfile = vendorProfiles.claude-code;

      # Strip outer quotes produced by toJSON so JSON string template slots stay valid.
      escapeJsonString = s: lib.removePrefix "\"" (lib.removeSuffix "\"" (builtins.toJSON s));

      validInitModes = [
        "auto"
        "systemd"
        "none"
      ];

      validateCachixCache =
        cache:
        let
          name = cache.name or "";
          publicKey = cache.publicKey or "";
          forbiddenKeys = builtins.filter (
            k:
            builtins.elem k [
              "authToken"
              "signingKey"
              "secret"
              "token"
            ]
          ) (builtins.attrNames cache);
        in
        if forbiddenKeys != [ ] then
          throw "remote-agent-nix-bootstrap: never pass secrets (${lib.concatStringsSep ", " forbiddenKeys}) in cachixCaches"
        else if !builtins.isString name || name == "" then
          throw "remote-agent-nix-bootstrap: cachixCaches entry requires a non-empty string 'name'"
        else if !builtins.isString publicKey || publicKey == "" then
          throw "remote-agent-nix-bootstrap: cachixCaches entry '${name}' requires a non-empty string 'publicKey'"
        else
          {
            substituter = "https://${name}.cachix.org";
            inherit publicKey;
          };

      renderNixCustomConf =
        {
          experimentalFeatures,
          maxJobs,
          cores,
          extraConfig,
        }:
        let
          forbiddenPatterns = [
            "access-tokens"
            "CACHIX_AUTH_TOKEN"
            "CACHIX_SIGNING_KEY"
          ];
          forbidden = builtins.filter (
            line: builtins.any (pattern: lib.hasInfix pattern line) forbiddenPatterns
          ) extraConfig;
          _ =
            if forbidden != [ ] then
              throw "remote-agent-nix-bootstrap: never bake access-tokens or Cachix secrets into generated nix.custom.conf"
            else
              null;
          lines = [
            "# Managed by remote-agent-nix-bootstrap"
          ]
          ++ lib.optional (
            experimentalFeatures != [ ]
          ) "experimental-features = ${lib.concatStringsSep " " experimentalFeatures}"
          ++ lib.optional (maxJobs != null) "max-jobs = ${toString maxJobs}"
          ++ lib.optional (cores != null) "cores = ${toString cores}"
          ++ extraConfig;
        in
        builtins.seq _ (lib.concatStringsSep "\n" lines);

      mkRemoteNixBootstrap =
        {
          pkgs,
          name ? "remote-nix-bootstrap.sh",
          initMode ? "auto",
          installerUrl ? "https://install.determinate.systems/nix",
          experimentalFeatures ? [
            "nix-command"
            "flakes"
          ],
          maxJobs ? "auto",
          cores ? null,
          cachixCaches ? [ ],
          extraSubstituters ? [ ],
          extraTrustedPublicKeys ? [ ],
          postBuildHook ? null,
          extraConfig ? [ ],
        }:
        assert lib.assertOneOf "initMode" initMode validInitModes;
        let
          resolvedCachix = map validateCachixCache cachixCaches;
          allExtraSubstituters = lib.unique ((map (c: c.substituter) resolvedCachix) ++ extraSubstituters);
          allExtraTrustedPublicKeys = lib.unique (
            (map (c: c.publicKey) resolvedCachix) ++ extraTrustedPublicKeys
          );
        in
        pkgs.replaceVarsWith {
          inherit name;
          src = ../templates/bootstrap.sh;
          isExecutable = true;
          replacements = {
            inherit initMode installerUrl;
            extraSubstituters = lib.concatStringsSep " " allExtraSubstituters;
            extraTrustedPublicKeys = lib.concatStringsSep " " allExtraTrustedPublicKeys;
            postBuildHook = if postBuildHook == null then "" else postBuildHook;
            nixCustomConf = renderNixCustomConf {
              inherit
                experimentalFeatures
                maxJobs
                cores
                extraConfig
                ;
            };
          };
        };

      mkAntigravitySetup =
        args:
        mkRemoteNixBootstrap (
          {
            name = antigravityProfile.setupScriptName;
            initMode = antigravityProfile.initMode;
          }
          // args
        );

      mkAntigravityEnvironmentJson =
        {
          pkgs,
          name ? antigravityProfile.environmentJsonName,
          installCommand ? antigravityProfile.defaultInstallCommand,
          terminals ? [ ],
        }:
        pkgs.replaceVarsWith {
          inherit name;
          src = ../templates/antigravity-environment.json.in;
          replacements = {
            installCommand = escapeJsonString installCommand;
            terminalsJson = builtins.toJSON terminals;
          };
        };

      mkClaudeCodeCloudSetup =
        args:
        mkRemoteNixBootstrap (
          {
            name = claudeCodeProfile.setupScriptName;
            initMode = claudeCodeProfile.initMode;
          }
          // args
        );

      mkClaudeCodeSessionStartHook =
        {
          pkgs,
          name ? claudeCodeProfile.sessionStartHookName,
          nixProfileBin ? "/nix/var/nix/profiles/default/bin",
          localBinDir ? "/usr/local/bin",
        }:
        pkgs.replaceVarsWith {
          inherit name;
          src = ../templates/claude-session-start.sh;
          isExecutable = true;
          replacements = {
            inherit nixProfileBin localBinDir;
            remoteEnvVar = claudeCodeProfile.remoteEnvVar;
            envFileVar = claudeCodeProfile.envFileVar;
          };
        };

      mkClaudeCodeSettingsJson =
        {
          pkgs,
          name ? claudeCodeProfile.settingsJsonName,
          hookCommand ? claudeCodeProfile.defaultHookCommand,
        }:
        pkgs.replaceVarsWith {
          inherit name;
          src = ../templates/claude-settings.json.in;
          replacements = {
            sessionStartEvent = escapeJsonString claudeCodeProfile.sessionStartEvent;
            sessionStartMatcher = escapeJsonString claudeCodeProfile.sessionStartMatcher;
            handlerType = escapeJsonString claudeCodeProfile.handlerType;
            hookCommand = escapeJsonString hookCommand;
          };
        };

      mkCachixWatchExec =
        {
          pkgs,
          name ? "cachix-watch-exec.sh",
          cacheName ? "",
          cachixBin ? "cachix",
        }:
        assert lib.assertMsg (builtins.isString cacheName)
          "remote-agent-nix-bootstrap: mkCachixWatchExec expects 'cacheName' to be a string";
        pkgs.replaceVarsWith {
          inherit name;
          src = ../templates/cachix-watch-exec.sh;
          isExecutable = true;
          replacements = {
            inherit cacheName cachixBin;
          };
        };

      mkCachixPostBuildHook =
        {
          pkgs,
          name ? "cachix-post-build-hook.sh",
          cacheName ? "",
          cachixBin ? "cachix",
        }:
        assert lib.assertMsg (builtins.isString cacheName)
          "remote-agent-nix-bootstrap: mkCachixPostBuildHook expects 'cacheName' to be a string";
        pkgs.replaceVarsWith {
          inherit name;
          src = ../templates/cachix-post-build-hook.sh;
          isExecutable = true;
          replacements = {
            inherit cacheName cachixBin;
          };
        };
    in
    {
      inherit
        vendorProfiles
        mkRemoteNixBootstrap
        mkAntigravitySetup
        mkAntigravityEnvironmentJson
        mkClaudeCodeCloudSetup
        mkClaudeCodeSessionStartHook
        mkClaudeCodeSettingsJson
        mkCachixWatchExec
        mkCachixPostBuildHook
        ;
    };
in
(mkLib harnessSpecsRegistry)
// {
  inherit mkLib;
  inherit (harnessSpecsLib) deriveHarnessSpec deriveVendorProfiles;
}
