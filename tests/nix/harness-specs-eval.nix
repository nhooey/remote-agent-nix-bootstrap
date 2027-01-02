{
  lib,
  bootstrapLib,
  fixtureRegistry,
}:
let
  expectFails =
    name: expr:
    let
      res = builtins.tryEval (builtins.deepSeq expr true);
    in
    if res.success then
      throw "harness-specs-eval: expected '${name}' to fail evaluation, but it succeeded"
    else
      true;

  missingHarness = {
    harnesses = builtins.removeAttrs fixtureRegistry.harnesses [ "claude-code" ];
  };

  missingHookEnvVar = fixtureRegistry // {
    harnesses = fixtureRegistry.harnesses // {
      claude-code = fixtureRegistry.harnesses.claude-code // {
        lifecycle = fixtureRegistry.harnesses.claude-code.lifecycle // {
          execution_model = fixtureRegistry.harnesses.claude-code.lifecycle.execution_model // {
            hook_env_vars =
              builtins.removeAttrs fixtureRegistry.harnesses.claude-code.lifecycle.execution_model.hook_env_vars
                [ "CLAUDE_ENV_FILE" ];
          };
        };
      };
    };
  };

  missingSessionStartNativeName = lib.recursiveUpdate fixtureRegistry {
    harnesses.claude-code.lifecycle.events."session.start".native_name = null;
  };

  missingCommandHandler = lib.recursiveUpdate fixtureRegistry {
    harnesses.claude-code.lifecycle.execution_model.handler_types = [ "http" ];
  };

  missingProjectHookScope = lib.recursiveUpdate fixtureRegistry {
    harnesses.antigravity-cli.discovery.artifacts."artifact.hooks".locations = [ ];
  };

  checks = [
    (expectFails "missing-harness" (bootstrapLib.deriveVendorProfiles missingHarness))
    (expectFails "missing-hook-env-var" (bootstrapLib.deriveVendorProfiles missingHookEnvVar))
    (expectFails "missing-session-start-native-name" (
      bootstrapLib.deriveVendorProfiles missingSessionStartNativeName
    ))
    (expectFails "missing-command-handler" (bootstrapLib.deriveVendorProfiles missingCommandHandler))
    (expectFails "missing-project-hook-scope" (
      bootstrapLib.deriveVendorProfiles missingProjectHookScope
    ))
  ];
in
builtins.all (x: x) checks
