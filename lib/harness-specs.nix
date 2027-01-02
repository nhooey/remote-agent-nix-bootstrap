{ lib }:
let
  rootPlaceholders = [
    "$CWD/"
    "$PROJECT_ROOT/"
  ];

  stripProjectRootPlaceholder =
    harnessId: artifactName: path:
    let
      matched = lib.findFirst (prefix: lib.hasPrefix prefix path) null rootPlaceholders;
    in
    if matched == null then
      throw "remote-agent-nix-bootstrap: harness '${harnessId}' ${artifactName} project location '${path}' must start with $CWD/ or $PROJECT_ROOT/"
    else
      lib.removePrefix matched path;

  findProjectLocation =
    harnessId: artifactName: artifact:
    let
      locations = artifact.locations or [ ];
      projectLoc = lib.findFirst (loc: (loc.scope or "") == "scope.project") null locations;
    in
    if projectLoc == null || !(builtins.isString (projectLoc.path or null)) then
      throw "remote-agent-nix-bootstrap: harness '${harnessId}' is missing a scope.project location for '${artifactName}'"
    else
      projectLoc;

  requireAttr =
    context: attrSet: name:
    if builtins.hasAttr name attrSet then
      attrSet.${name}
    else
      throw "remote-agent-nix-bootstrap: missing required ${context} '${name}'";

  requireHookEnvVar =
    harnessId: hookEnvVars: name:
    if builtins.hasAttr name hookEnvVars then
      name
    else
      throw "remote-agent-nix-bootstrap: missing required harness '${harnessId}' hook_env_vars '${name}'";

  requireElem =
    context: list: value:
    if builtins.elem value list then
      value
    else
      throw "remote-agent-nix-bootstrap: ${context} does not support '${value}'";

  requireSessionStartMatcher =
    harnessId: event: matcher:
    let
      matcherDoc = event.matcher or "";
    in
    if builtins.isString matcherDoc && lib.hasInfix "`${matcher}`" matcherDoc then
      matcher
    else
      throw "remote-agent-nix-bootstrap: harness '${harnessId}' session.start matcher does not document '${matcher}'";

  deriveHarnessSpec =
    registry: harnessId:
    let
      harnesses = requireAttr "registry section" registry "harnesses";
      harness = requireAttr "harness in agent-harness-specs" harnesses harnessId;
      meta = requireAttr "harness '${harnessId}' section" harness "meta";
      discovery = requireAttr "harness '${harnessId}' section" harness "discovery";
      lifecycle = requireAttr "harness '${harnessId}' section" harness "lifecycle";

      artifacts = requireAttr "harness '${harnessId}' discovery section" discovery "artifacts";
      hooksArtifact = requireAttr "harness '${harnessId}' discovery artifact" artifacts "artifact.hooks";
      settingsArtifact =
        requireAttr "harness '${harnessId}' discovery artifact" artifacts
          "artifact.settings";

      projectHooksLoc = findProjectLocation harnessId "artifact.hooks" hooksArtifact;
      projectSettingsLoc = findProjectLocation harnessId "artifact.settings" settingsArtifact;
      projectHooksPath = stripProjectRootPlaceholder harnessId "artifact.hooks" projectHooksLoc.path;
      projectSettingsPath =
        stripProjectRootPlaceholder harnessId "artifact.settings"
          projectSettingsLoc.path;

      executionModel = requireAttr "harness '${harnessId}' lifecycle section" lifecycle "execution_model";
      events = requireAttr "harness '${harnessId}' lifecycle section" lifecycle "events";
      sessionStartEvent = requireAttr "harness '${harnessId}' lifecycle event" events "session.start";
      sessionStartEventName = sessionStartEvent.native_name or null;
      _ =
        if !builtins.isString sessionStartEventName || sessionStartEventName == "" then
          throw "remote-agent-nix-bootstrap: harness '${harnessId}' lifecycle event 'session.start' has no native_name"
        else
          null;
    in
    builtins.seq _ {
      harness = harnessId;
      displayName = meta.display_name or harnessId;
      vendor = meta.vendor or "";
      binary = meta.binary or "";
      projectConfigDir = builtins.dirOf projectHooksPath;
      inherit
        projectHooksPath
        projectSettingsPath
        sessionStartEvent
        sessionStartEventName
        ;
      handlerTypes = executionModel.handler_types or [ ];
      configShapes = executionModel.config_shapes or [ ];
      hookEnvVars = executionModel.hook_env_vars or { };
    };

  deriveVendorProfiles =
    registry:
    let
      antigravitySpec = deriveHarnessSpec registry "antigravity-cli";
      antigravityHandlerType =
        requireElem "harness 'antigravity-cli' handler_types" antigravitySpec.handlerTypes
          "command";
      antigravityConfigShape =
        requireElem "harness 'antigravity-cli' config_shapes" antigravitySpec.configShapes
          "flat";

      claudeSpec = deriveHarnessSpec registry "claude-code";
      claudeHandlerType =
        requireElem "harness 'claude-code' handler_types" claudeSpec.handlerTypes
          "command";
      claudeConfigShape =
        requireElem "harness 'claude-code' config_shapes" claudeSpec.configShapes
          "grouped";
      claudeSessionStartMatcher =
        requireSessionStartMatcher "claude-code" claudeSpec.sessionStartEvent
          "startup";
      claudeProjectDirEnvVar =
        requireHookEnvVar "claude-code" claudeSpec.hookEnvVars
          "CLAUDE_PROJECT_DIR";
      claudeRemoteEnvVar = requireHookEnvVar "claude-code" claudeSpec.hookEnvVars "CLAUDE_CODE_REMOTE";
      claudeEnvFileVar = requireHookEnvVar "claude-code" claudeSpec.hookEnvVars "CLAUDE_ENV_FILE";
      claudeHookScriptPath = "${claudeSpec.projectConfigDir}/hooks/nix-session-start.sh";
    in
    {
      antigravity = {
        harnessId = antigravitySpec.harness;
        setupScriptName = "antigravity-env-setup.sh";
        initMode = "systemd";
        environmentJsonName = "antigravity-environment.json";
        environmentConfigPath = "${antigravitySpec.projectConfigDir}/environment.json";
        defaultInstallCommand = "sh /home/antigravity/env-setup.sh";
        projectConfigDir = antigravitySpec.projectConfigDir;
        projectHooksPath = antigravitySpec.projectHooksPath;
        projectSettingsPath = antigravitySpec.projectSettingsPath;
        sessionStartEvent = antigravitySpec.sessionStartEventName;
        handlerType = antigravityHandlerType;
        configShape = antigravityConfigShape;
      };

      claude-code = {
        harnessId = claudeSpec.harness;
        setupScriptName = "claude-code-cloud-setup.sh";
        initMode = "none";
        sessionStartHookName = "claude-session-start.sh";
        settingsJsonName = "claude-settings.json";
        projectConfigDir = claudeSpec.projectConfigDir;
        projectHooksPath = claudeSpec.projectHooksPath;
        projectSettingsPath = claudeSpec.projectSettingsPath;
        hookScriptPath = claudeHookScriptPath;
        sessionStartEvent = claudeSpec.sessionStartEventName;
        sessionStartMatcher = claudeSessionStartMatcher;
        handlerType = claudeHandlerType;
        configShape = claudeConfigShape;
        projectDirEnvVar = claudeProjectDirEnvVar;
        remoteEnvVar = claudeRemoteEnvVar;
        envFileVar = claudeEnvFileVar;
        defaultHookCommand = "sh \"\$${claudeProjectDirEnvVar}/${claudeHookScriptPath}\"";
      };
    };
in
{
  inherit
    deriveHarnessSpec
    deriveVendorProfiles
    ;
}
