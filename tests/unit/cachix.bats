#!/usr/bin/env bats

load ../helpers/test_helper

setup() {
  setup_sandbox
}

teardown() {
  teardown_sandbox
}

@test "cachixCaches renders public substituters, keys, and optional post-build-hook into nix.custom.conf" {
  printf 'systemd\n' >"$PID1_COMM_FILE"

  run sh "$BOOTSTRAP_CACHIX"
  [ "$status" -eq 0 ]

  grep -q '^extra-substituters = https://example\.cachix\.org https://extra\.cachix\.org https://cache\.example\.org$' "$NIX_CONF_DIR/nix.custom.conf"
  grep -q '^extra-trusted-public-keys = example\.cachix\.org-1:AAAA= extra\.cachix\.org-1:BBBB= cache\.example\.org-1:CCCC=$' "$NIX_CONF_DIR/nix.custom.conf"
  grep -q '^post-build-hook = /etc/nix/cachix-post-build-hook\.sh$' "$NIX_CONF_DIR/nix.custom.conf"
  ! grep -qi 'token' "$NIX_CONF_DIR/nix.custom.conf"
}

@test "cachix-watch-exec degrades to read-only execution when CACHIX_AUTH_TOKEN is unset" {
  unset CACHIX_AUTH_TOKEN

  run sh "$CACHIX_WATCH_EXEC" printf '%s\n' "read-only-ok"
  [ "$status" -eq 0 ]
  [ "$output" = "read-only-ok" ]
  ! grep -q '^cachix ' "$CALL_LOG"
}

@test "cachix-watch-exec degrades to read-only execution when CACHIX_AUTH_TOKEN is empty" {
  CACHIX_AUTH_TOKEN="" run sh "$CACHIX_WATCH_EXEC" printf '%s\n' "empty-token-ok"
  [ "$status" -eq 0 ]
  [ "$output" = "empty-token-ok" ]
  ! grep -q '^cachix ' "$CALL_LOG"
}

@test "cachix-watch-exec degrades to read-only execution when cachix binary is missing" {
  CACHIX_AUTH_TOKEN="proxy-injected" CACHIX_BIN="$TEST_TMP/missing-cachix" \
    run sh "$CACHIX_WATCH_EXEC" printf '%s\n' "missing-bin-ok"
  [ "$status" -eq 0 ]
  [ "$output" = "missing-bin-ok" ]
  ! grep -q '^cachix ' "$CALL_LOG"
}

@test "cachix-watch-exec wraps command with cachix watch-exec when CACHIX_AUTH_TOKEN is set" {
  CACHIX_AUTH_TOKEN="proxy-injected" \
    run sh "$CACHIX_WATCH_EXEC" printf '%s\n' "warmed-ok"
  [ "$status" -eq 0 ]
  [ "$output" = "warmed-ok" ]
  grep -q '^cachix watch-exec example -- printf %s\\n warmed-ok$' "$CALL_LOG"
}

@test "cachix-watch-exec exits 2 when called without a command" {
  run sh "$CACHIX_WATCH_EXEC"
  [ "$status" -eq 2 ]
}

@test "cachix-post-build-hook exits 0 without pushing when CACHIX_AUTH_TOKEN is unset" {
  unset CACHIX_AUTH_TOKEN

  OUT_PATHS="/nix/store/aaa-pkg /nix/store/bbb-pkg" run sh "$CACHIX_POST_BUILD_HOOK"
  [ "$status" -eq 0 ]
  ! grep -q '^cachix ' "$CALL_LOG"
}

@test "cachix-post-build-hook exits 0 without pushing when OUT_PATHS is empty or whitespace" {
  CACHIX_AUTH_TOKEN="proxy-injected" OUT_PATHS="   " run sh "$CACHIX_POST_BUILD_HOOK"
  [ "$status" -eq 0 ]
  ! grep -q '^cachix ' "$CALL_LOG"
}

@test "cachix-post-build-hook exits 0 without pushing when cachix binary is missing" {
  CACHIX_AUTH_TOKEN="proxy-injected" CACHIX_BIN="$TEST_TMP/missing-cachix" \
    OUT_PATHS="/nix/store/aaa-pkg" run sh "$CACHIX_POST_BUILD_HOOK"
  [ "$status" -eq 0 ]
  ! grep -q '^cachix ' "$CALL_LOG"
}

@test "cachix-post-build-hook pushes all OUT_PATHS to Cachix when CACHIX_AUTH_TOKEN is set" {
  CACHIX_AUTH_TOKEN="proxy-injected" \
    OUT_PATHS="/nix/store/aaa-pkg /nix/store/bbb-pkg" \
    run sh "$CACHIX_POST_BUILD_HOOK"
  [ "$status" -eq 0 ]
  grep -q '^cachix push example$' "$CALL_LOG"
  grep -q '^cachix-push-path /nix/store/aaa-pkg$' "$CALL_LOG"
  grep -q '^cachix-push-path /nix/store/bbb-pkg$' "$CALL_LOG"
}

@test "cachix-post-build-hook warns and exits 0 when cachix push fails" {
  CACHIX_AUTH_TOKEN="proxy-injected" CACHIX_STUB_FAIL=1 \
    OUT_PATHS="/nix/store/aaa-pkg" \
    run sh "$CACHIX_POST_BUILD_HOOK"
  [ "$status" -eq 0 ]
  [[ "$output" == *"warning: cachix push to example failed"* ]]
}

@test "Antigravity bootstrap renders Cachix substituter and key from runtime environment variables with zero secrets" {
  printf 'systemd\n' >"$PID1_COMM_FILE"

  CACHIX_CACHE_NAME="my-cache" \
    CACHIX_PUBLIC_KEY="my-cache.cachix.org-1:AAAA=" \
    run sh "$BOOTSTRAP_ANTIGRAVITY"
  [ "$status" -eq 0 ]

  grep -q '^installer install linux --no-confirm$' "$CALL_LOG"
  grep -q '^systemctl restart nix-daemon$' "$CALL_LOG"
  grep -q '^extra-substituters = https://my-cache\.cachix\.org$' "$NIX_CONF_DIR/nix.custom.conf"
  grep -q '^extra-trusted-public-keys = my-cache\.cachix\.org-1:AAAA=$' "$NIX_CONF_DIR/nix.custom.conf"
  ! grep -Eqi 'token|secret|signing' "$NIX_CONF_DIR/nix.custom.conf"
}

@test "Claude Code Cloud bootstrap renders generic substituter, key, and post-build-hook from runtime environment variables" {
  printf 'systemd\n' >"$PID1_COMM_FILE"

  NIX_EXTRA_SUBSTITUTERS="https://cache.example.org" \
    NIX_EXTRA_TRUSTED_PUBLIC_KEYS="cache.example.org-1:BBBB=" \
    NIX_POST_BUILD_HOOK="/etc/nix/cachix-post-build-hook.sh" \
    run sh "$BOOTSTRAP_CLAUDE_CODE"
  [ "$status" -eq 0 ]

  grep -q '^installer install linux --init none --no-confirm$' "$CALL_LOG"
  ! grep -q '^systemctl ' "$CALL_LOG"
  grep -q '^extra-substituters = https://cache\.example\.org$' "$NIX_CONF_DIR/nix.custom.conf"
  grep -q '^extra-trusted-public-keys = cache\.example\.org-1:BBBB=$' "$NIX_CONF_DIR/nix.custom.conf"
  grep -q '^post-build-hook = /etc/nix/cachix-post-build-hook\.sh$' "$NIX_CONF_DIR/nix.custom.conf"
  ! grep -Eqi 'token|secret|signing' "$NIX_CONF_DIR/nix.custom.conf"
}

@test "generic bootstrap combines NIX_EXTRA_SUBSTITUTERS with CACHIX_CACHE_NAME" {
  printf 'sh\n' >"$PID1_COMM_FILE"

  NIX_EXTRA_SUBSTITUTERS="https://cache.example.org" \
    NIX_EXTRA_TRUSTED_PUBLIC_KEYS="cache.example.org-1:AAAA=" \
    CACHIX_CACHE_NAME="my-cache" \
    CACHIX_PUBLIC_KEY="my-cache.cachix.org-1:BBBB=" \
    run sh "$BOOTSTRAP_GENERIC"
  [ "$status" -eq 0 ]

  grep -q '^extra-substituters = https://cache\.example\.org https://my-cache\.cachix\.org$' "$NIX_CONF_DIR/nix.custom.conf"
  grep -q '^extra-trusted-public-keys = cache\.example\.org-1:AAAA= my-cache\.cachix\.org-1:BBBB=$' "$NIX_CONF_DIR/nix.custom.conf"
}

@test "generic cachix-watch-exec pushes to CACHIX_CACHE_NAME when set and degrades when unset" {
  CACHIX_CACHE_NAME="my-cache" CACHIX_AUTH_TOKEN="proxy-injected" \
    run sh "$CACHIX_WATCH_EXEC_GENERIC" printf '%s\n' "generic-warmed"
  [ "$status" -eq 0 ]
  [ "$output" = "generic-warmed" ]
  grep -q '^cachix watch-exec my-cache -- printf %s\\n generic-warmed$' "$CALL_LOG"

  : >"$CALL_LOG"
  unset CACHIX_CACHE_NAME
  CACHIX_AUTH_TOKEN="proxy-injected" \
    run sh "$CACHIX_WATCH_EXEC_GENERIC" printf '%s\n' "generic-no-cache"
  [ "$status" -eq 0 ]
  [ "$output" = "generic-no-cache" ]
  ! grep -q '^cachix ' "$CALL_LOG"

  : >"$CALL_LOG"
  unset CACHIX_AUTH_TOKEN
  CACHIX_CACHE_NAME="my-cache" \
    run sh "$CACHIX_WATCH_EXEC_GENERIC" printf '%s\n' "generic-readonly"
  [ "$status" -eq 0 ]
  [ "$output" = "generic-readonly" ]
  ! grep -q '^cachix ' "$CALL_LOG"
}

@test "generic cachix-post-build-hook pushes to CACHIX_CACHE_NAME when set and skips when unset" {
  CACHIX_CACHE_NAME="my-cache" CACHIX_AUTH_TOKEN="proxy-injected" \
    OUT_PATHS="/nix/store/aaa-example" \
    run sh "$CACHIX_POST_BUILD_HOOK_GENERIC"
  [ "$status" -eq 0 ]
  grep -q '^cachix push my-cache$' "$CALL_LOG"
  grep -q '^cachix-push-path /nix/store/aaa-example$' "$CALL_LOG"

  : >"$CALL_LOG"
  unset CACHIX_CACHE_NAME
  CACHIX_AUTH_TOKEN="proxy-injected" \
    OUT_PATHS="/nix/store/aaa-example" \
    run sh "$CACHIX_POST_BUILD_HOOK_GENERIC"
  [ "$status" -eq 0 ]
  ! grep -q '^cachix ' "$CALL_LOG"

  : >"$CALL_LOG"
  unset CACHIX_AUTH_TOKEN
  CACHIX_CACHE_NAME="my-cache" \
    OUT_PATHS="/nix/store/aaa-example" \
    run sh "$CACHIX_POST_BUILD_HOOK_GENERIC"
  [ "$status" -eq 0 ]
  ! grep -q '^cachix ' "$CALL_LOG"
}
