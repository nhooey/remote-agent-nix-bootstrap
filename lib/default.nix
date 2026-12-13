{ lib }:
let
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
      extraSubstituters,
      extraTrustedPublicKeys,
      postBuildHook ? null,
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
      ++ lib.optional (
        extraSubstituters != [ ]
      ) "extra-substituters = ${lib.concatStringsSep " " extraSubstituters}"
      ++ lib.optional (
        extraTrustedPublicKeys != [ ]
      ) "extra-trusted-public-keys = ${lib.concatStringsSep " " extraTrustedPublicKeys}"
      ++ lib.optional (postBuildHook != null) "post-build-hook = ${postBuildHook}"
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
      cores ? 0,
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
        nixCustomConf = renderNixCustomConf {
          inherit
            experimentalFeatures
            maxJobs
            cores
            postBuildHook
            extraConfig
            ;
          extraSubstituters = allExtraSubstituters;
          extraTrustedPublicKeys = allExtraTrustedPublicKeys;
        };
      };
    };

  mkAntigravitySetup =
    args:
    mkRemoteNixBootstrap (
      {
        name = "antigravity-env-setup.sh";
        initMode = "systemd";
      }
      // args
    );

  mkAntigravityEnvironmentJson =
    {
      pkgs,
      name ? "antigravity-environment.json",
      installCommand ? "sh /home/antigravity/env-setup.sh",
      terminals ? [ ],
    }:
    pkgs.replaceVarsWith {
      inherit name;
      src = ../templates/antigravity-environment.json.in;
      replacements = {
        inherit installCommand;
        terminalsJson = builtins.toJSON terminals;
      };
    };

  mkClaudeCodeCloudSetup =
    args:
    mkRemoteNixBootstrap (
      {
        name = "claude-code-cloud-setup.sh";
        initMode = "none";
      }
      // args
    );

  mkClaudeCodeSessionStartHook =
    {
      pkgs,
      name ? "claude-session-start.sh",
      nixProfileBin ? "/nix/var/nix/profiles/default/bin",
      localBinDir ? "/usr/local/bin",
    }:
    pkgs.replaceVarsWith {
      inherit name;
      src = ../templates/claude-session-start.sh;
      isExecutable = true;
      replacements = {
        inherit nixProfileBin localBinDir;
      };
    };

  mkClaudeCodeSettingsJson =
    {
      pkgs,
      name ? "claude-settings.json",
      hookCommand ? "sh \"$CLAUDE_PROJECT_DIR/.claude/hooks/nix-session-start.sh\"",
    }:
    pkgs.replaceVarsWith {
      inherit name;
      src = ../templates/claude-settings.json.in;
      replacements = {
        # Strip outer quotes produced by toJSON so the JSON template stays valid.
        hookCommand = lib.removePrefix "\"" (lib.removeSuffix "\"" (builtins.toJSON hookCommand));
      };
    };

  mkCachixWatchExec =
    {
      pkgs,
      name ? "cachix-watch-exec.sh",
      cacheName,
      cachixBin ? "cachix",
    }:
    assert lib.assertMsg (
      builtins.isString cacheName && cacheName != ""
    ) "remote-agent-nix-bootstrap: mkCachixWatchExec requires a non-empty string 'cacheName'";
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
      cacheName,
      cachixBin ? "cachix",
    }:
    assert lib.assertMsg (
      builtins.isString cacheName && cacheName != ""
    ) "remote-agent-nix-bootstrap: mkCachixPostBuildHook requires a non-empty string 'cacheName'";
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
    mkRemoteNixBootstrap
    mkAntigravitySetup
    mkAntigravityEnvironmentJson
    mkClaudeCodeCloudSetup
    mkClaudeCodeSessionStartHook
    mkClaudeCodeSettingsJson
    mkCachixWatchExec
    mkCachixPostBuildHook
    ;
}
