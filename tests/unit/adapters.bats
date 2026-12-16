#!/usr/bin/env bats

load ../helpers/test_helper

setup() {
  setup_sandbox
}

teardown() {
  teardown_sandbox
}

@test "antigravity setup forces systemd initMode" {
  printf 'sh\n' >"$PID1_COMM_FILE"

  run sh "$BOOTSTRAP_ANTIGRAVITY"
  [ "$status" -eq 0 ]

  grep -q '^installer install linux --no-confirm$' "$CALL_LOG"
  grep -q '^systemctl restart nix-daemon$' "$CALL_LOG"
}

@test "antigravity environment.json is valid JSON with install command and terminals array" {
  run jq -e '(.install | type == "string") and (.terminals | type == "array")' "$ANTIGRAVITY_ENV_JSON"
  [ "$status" -eq 0 ]
}

@test "claude code cloud setup forces --init none even when PID 1 is systemd" {
  printf 'systemd\n' >"$PID1_COMM_FILE"

  run sh "$BOOTSTRAP_CLAUDE_CODE"
  [ "$status" -eq 0 ]

  grep -q '^installer install linux --init none --no-confirm$' "$CALL_LOG"
  ! grep -q '^systemctl ' "$CALL_LOG"
}

@test "claude SessionStart hook is a no-op when CLAUDE_CODE_REMOTE is unset" {
  env_file="$TEST_TMP/claude.env"
  unset CLAUDE_CODE_REMOTE

  CLAUDE_ENV_FILE="$env_file" run sh "$CLAUDE_SESSION_START"
  [ "$status" -eq 0 ]
  [ ! -f "$env_file" ]
}

@test "claude SessionStart hook exports Nix PATH when CLAUDE_CODE_REMOTE=true and is idempotent" {
  env_file="$TEST_TMP/claude.env"

  CLAUDE_CODE_REMOTE=true CLAUDE_ENV_FILE="$env_file" run sh "$CLAUDE_SESSION_START"
  [ "$status" -eq 0 ]
  grep -Fq '/nix/var/nix/profiles/default/bin:/usr/local/bin' "$env_file"

  CLAUDE_CODE_REMOTE=true CLAUDE_ENV_FILE="$env_file" run sh "$CLAUDE_SESSION_START"
  [ "$status" -eq 0 ]
  count="$(grep -Fc '/nix/var/nix/profiles/default/bin' "$env_file")"
  [ "$count" -eq 1 ]
}

@test "claude settings.json is valid JSON with SessionStart hook" {
  run jq -e '.hooks.SessionStart[0].hooks[0].type == "command"' "$CLAUDE_SETTINGS_JSON"
  [ "$status" -eq 0 ]
}
