#!/usr/bin/env bats

@test "claude settings.json derives event, matcher, handler type, and hook command from pinned agent-harness-specs" {
  event_name="$(jq -r '.harnesses."claude-code".lifecycle.events."session.start".native_name' "$HARNESS_SPECS_REGISTRY_JSON")"
  [ -n "$event_name" ]
  [ "$event_name" != "null" ]

  run jq -e --arg event "$event_name" '
    (.hooks | keys) == [$event]
    and .hooks[$event][0].matcher == "startup"
    and .hooks[$event][0].hooks[0].type == "command"
    and .hooks[$event][0].hooks[0].command == "sh \"$CLAUDE_PROJECT_DIR/.claude/hooks/nix-session-start.sh\""
  ' "$CLAUDE_SETTINGS_JSON"
  [ "$status" -eq 0 ]

  run jq -e '
    (.harnesses."claude-code".lifecycle.execution_model.handler_types | index("command")) != null
    and (.harnesses."claude-code".lifecycle.execution_model.config_shapes | index("grouped")) != null
    and (.harnesses."claude-code".lifecycle.execution_model.hook_env_vars | has("CLAUDE_PROJECT_DIR"))
    and (.harnesses."claude-code".lifecycle.execution_model.hook_env_vars | has("CLAUDE_CODE_REMOTE"))
    and (.harnesses."claude-code".lifecycle.execution_model.hook_env_vars | has("CLAUDE_ENV_FILE"))
  ' "$HARNESS_SPECS_REGISTRY_JSON"
  [ "$status" -eq 0 ]
}

@test "claude SessionStart hook script binds env vars declared in pinned agent-harness-specs" {
  grep -Fq 'remote_env_var="CLAUDE_CODE_REMOTE"' "$CLAUDE_SESSION_START"
  grep -Fq 'env_file_var="CLAUDE_ENV_FILE"' "$CLAUDE_SESSION_START"
}

@test "vendorProfiles derive discovery and lifecycle metadata from pinned agent-harness-specs" {
  run jq -e '
    .antigravity.harnessId == "antigravity-cli"
    and .antigravity.projectConfigDir == ".agents"
    and .antigravity.projectHooksPath == ".agents/hooks.json"
    and .antigravity.environmentConfigPath == ".agents/environment.json"
    and .antigravity.sessionStartEvent == "SessionStart"
    and .antigravity.handlerType == "command"
    and .antigravity.configShape == "flat"
    and ."claude-code".harnessId == "claude-code"
    and ."claude-code".projectConfigDir == ".claude"
    and ."claude-code".projectHooksPath == ".claude/settings.json"
    and ."claude-code".hookScriptPath == ".claude/hooks/nix-session-start.sh"
    and ."claude-code".sessionStartEvent == "SessionStart"
    and ."claude-code".sessionStartMatcher == "startup"
    and ."claude-code".handlerType == "command"
    and ."claude-code".configShape == "grouped"
    and ."claude-code".projectDirEnvVar == "CLAUDE_PROJECT_DIR"
    and ."claude-code".remoteEnvVar == "CLAUDE_CODE_REMOTE"
    and ."claude-code".envFileVar == "CLAUDE_ENV_FILE"
  ' "$VENDOR_PROFILES_JSON"
  [ "$status" -eq 0 ]
}

@test "custom harness registry fixture drives generated settings.json and vendor profiles" {
  run jq -e '
    (.hooks | keys) == ["CustomSessionStart"]
    and .hooks.CustomSessionStart[0].matcher == "startup"
    and .hooks.CustomSessionStart[0].hooks[0].type == "command"
    and .hooks.CustomSessionStart[0].hooks[0].command == "sh \"$CLAUDE_PROJECT_DIR/.custom-claude/hooks/nix-session-start.sh\""
  ' "$FIXTURE_CLAUDE_SETTINGS_JSON"
  [ "$status" -eq 0 ]

  run jq -e '
    .antigravity.projectConfigDir == ".custom-agents"
    and .antigravity.environmentConfigPath == ".custom-agents/environment.json"
    and .antigravity.sessionStartEvent == "FixtureAntigravityStart"
    and ."claude-code".projectConfigDir == ".custom-claude"
    and ."claude-code".projectHooksPath == ".custom-claude/settings.json"
    and ."claude-code".sessionStartEvent == "CustomSessionStart"
  ' "$FIXTURE_VENDOR_PROFILES_JSON"
  [ "$status" -eq 0 ]
}
