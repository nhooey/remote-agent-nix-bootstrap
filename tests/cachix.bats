#!/usr/bin/env bats

load test_helper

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
