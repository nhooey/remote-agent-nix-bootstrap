{ lib }:
let
  validInitModes = [
    "auto"
    "systemd"
    "none"
  ];

  renderNixCustomConf =
    {
      experimentalFeatures,
      maxJobs,
      cores,
      extraSubstituters,
      extraTrustedPublicKeys,
      extraConfig,
    }:
    let
      forbidden = builtins.filter (line: lib.hasInfix "access-tokens" line) extraConfig;
      _ =
        if forbidden != [ ] then
          throw "remote-agent-nix-bootstrap: never bake access-tokens into generated nix.custom.conf"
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
      extraSubstituters ? [ ],
      extraTrustedPublicKeys ? [ ],
      extraConfig ? [ ],
    }:
    assert lib.assertOneOf "initMode" initMode validInitModes;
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
            extraSubstituters
            extraTrustedPublicKeys
            extraConfig
            ;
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
in
{
  inherit
    mkRemoteNixBootstrap
    mkAntigravitySetup
    mkAntigravityEnvironmentJson
    mkClaudeCodeCloudSetup
    mkClaudeCodeSessionStartHook
    mkClaudeCodeSettingsJson
    ;
}
