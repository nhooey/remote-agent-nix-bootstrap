#!/usr/bin/env bats

load ../helpers/test_helper

setup() {
  setup_sandbox
}

teardown() {
  teardown_sandbox
}

@test "fresh systemd VM installs Determinate Nix with systemd, symlinks nix*, writes nix.custom.conf, restarts daemon" {
  printf 'systemd\n' >"$PID1_COMM_FILE"

  run sh "$BOOTSTRAP_GENERIC"
  [ "$status" -eq 0 ]

  grep -q '^curl .*https://install.determinate.systems/nix' "$CALL_LOG"
  grep -q '^installer install linux --no-confirm$' "$CALL_LOG"
  grep -q '^systemctl restart nix-daemon$' "$CALL_LOG"

  [ -L "$LOCAL_BIN_DIR/nix" ]
  [ -L "$LOCAL_BIN_DIR/nix-build" ]
  [ -f "$NIX_CONF_DIR/nix.custom.conf" ]
  grep -q '^experimental-features = nix-command flakes$' "$NIX_CONF_DIR/nix.custom.conf"
  grep -q '^max-jobs = auto$' "$NIX_CONF_DIR/nix.custom.conf"
  ! grep -q '^cores =' "$NIX_CONF_DIR/nix.custom.conf"
  mode="$(stat -c '%a' "$NIX_CONF_DIR/nix.custom.conf" 2>/dev/null || stat -f '%Lp' "$NIX_CONF_DIR/nix.custom.conf")"
  [ "$mode" = "644" ]
}

@test "fresh non-systemd VM installs Determinate Nix with --init none and skips systemctl" {
  printf 'sh\n' >"$PID1_COMM_FILE"

  run sh "$BOOTSTRAP_GENERIC"
  [ "$status" -eq 0 ]

  grep -q '^installer install linux --init none --no-confirm$' "$CALL_LOG"
  ! grep -q '^systemctl ' "$CALL_LOG"
  [ -L "$LOCAL_BIN_DIR/nix" ]
  [ -f "$NIX_CONF_DIR/nix.custom.conf" ]
}

@test "cached snapshot VM skips download and installer while reconciling symlinks and nix.custom.conf" {
  printf 'sh\n' >"$PID1_COMM_FILE"
  mkdir -p "$NIX_PROFILE_BIN"
  printf '#!/bin/sh\necho cached-nix\n' >"$NIX_PROFILE_BIN/nix"
  chmod +x "$NIX_PROFILE_BIN/nix"

  run sh "$BOOTSTRAP_GENERIC"
  [ "$status" -eq 0 ]

  ! grep -q '^curl ' "$CALL_LOG"
  ! grep -q '^installer ' "$CALL_LOG"
  [ -L "$LOCAL_BIN_DIR/nix" ]
  [ -f "$NIX_CONF_DIR/nix.custom.conf" ]
}

@test "re-running bootstrap is idempotent and skips second download" {
  printf 'systemd\n' >"$PID1_COMM_FILE"

  run sh "$BOOTSTRAP_GENERIC"
  [ "$status" -eq 0 ]

  : >"$CALL_LOG"
  run sh "$BOOTSTRAP_GENERIC"
  [ "$status" -eq 0 ]

  ! grep -q '^curl ' "$CALL_LOG"
  ! grep -q '^installer ' "$CALL_LOG"
  [ -L "$LOCAL_BIN_DIR/nix" ]
  [ -f "$NIX_CONF_DIR/nix.custom.conf" ]
}

@test "custom substituters and keys render into nix.custom.conf" {
  printf 'sh\n' >"$PID1_COMM_FILE"

  run sh "$BOOTSTRAP_CUSTOM"
  [ "$status" -eq 0 ]

  grep -q '^extra-substituters = https://cache.example.org$' "$NIX_CONF_DIR/nix.custom.conf"
  grep -q '^extra-trusted-public-keys = cache.example.org-1:AAAA=$' "$NIX_CONF_DIR/nix.custom.conf"
  grep -q '^max-jobs = 2$' "$NIX_CONF_DIR/nix.custom.conf"
  grep -q '^cores = 2$' "$NIX_CONF_DIR/nix.custom.conf"
  grep -q '^fallback = true$' "$NIX_CONF_DIR/nix.custom.conf"
}

@test "runtime NIX_GITHUB_TOKEN isolates access-tokens into mode 0600 nix.tokens.conf via !include and removes it when unset" {
  printf 'sh\n' >"$PID1_COMM_FILE"

  NIX_GITHUB_TOKEN="placeholder-token" run sh "$BOOTSTRAP_GENERIC"
  [ "$status" -eq 0 ]
  [ -f "$NIX_CONF_DIR/nix.tokens.conf" ]
  grep -q '^access-tokens = github.com=placeholder-token$' "$NIX_CONF_DIR/nix.tokens.conf"
  tokens_mode="$(stat -c '%a' "$NIX_CONF_DIR/nix.tokens.conf" 2>/dev/null || stat -f '%Lp' "$NIX_CONF_DIR/nix.tokens.conf")"
  [ "$tokens_mode" = "600" ]
  conf_mode="$(stat -c '%a' "$NIX_CONF_DIR/nix.custom.conf" 2>/dev/null || stat -f '%Lp' "$NIX_CONF_DIR/nix.custom.conf")"
  [ "$conf_mode" = "644" ]
  grep -q '^!include nix\.tokens\.conf$' "$NIX_CONF_DIR/nix.custom.conf"
  ! grep -q 'access-tokens' "$NIX_CONF_DIR/nix.custom.conf"
  ! grep -q 'placeholder-token' "$NIX_CONF_DIR/nix.custom.conf"
  grep -q 'mktemp .*\.nix\.tokens\.conf\.' "$CALL_LOG"
  grep -q 'mv -f .*nix\.tokens\.conf$' "$CALL_LOG"
  grep -q 'mktemp .*\.nix\.custom\.conf\.' "$CALL_LOG"
  grep -q 'mv -f .*nix\.custom\.conf$' "$CALL_LOG"
  [ -z "$(ls -A "$NIX_CONF_DIR" | grep '^\.nix\.' || true)" ]

  run env -u NIX_GITHUB_TOKEN sh "$BOOTSTRAP_GENERIC"
  [ "$status" -eq 0 ]
  [ ! -e "$NIX_CONF_DIR/nix.tokens.conf" ]
  ! grep -q '!include nix\.tokens\.conf' "$NIX_CONF_DIR/nix.custom.conf"
  ! grep -q 'access-tokens' "$NIX_CONF_DIR/nix.custom.conf"
  [ -z "$(ls -A "$NIX_CONF_DIR" | grep '^\.nix\.' || true)" ]
}

@test "generated bootstrap script stays compact (<= 110 lines)" {
  line_count="$(wc -l <"$BOOTSTRAP_GENERIC" | tr -d ' ')"
  [ "$line_count" -le 110 ]
}
