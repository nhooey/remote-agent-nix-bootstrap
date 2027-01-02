#!/usr/bin/env bash
# Shared bats test helpers and stub builders for remote-agent-nix-bootstrap.

setup_sandbox() {
  TEST_TMP="$(mktemp -d)"
  STUB_BIN="$TEST_TMP/stub-bin"
  CALL_LOG="$TEST_TMP/calls.log"
  NIX_PROFILE_BIN="$TEST_TMP/nix/var/nix/profiles/default/bin"
  LOCAL_BIN_DIR="$TEST_TMP/usr/local/bin"
  NIX_CONF_DIR="$TEST_TMP/etc/nix"
  PID1_COMM_FILE="$TEST_TMP/proc/1/comm"

  mkdir -p "$STUB_BIN" "$(dirname "$PID1_COMM_FILE")"
  : >"$CALL_LOG"

  stubs_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/stubs" && pwd)"
  cp "$stubs_dir/installer.sh" "$STUB_BIN/installer.sh"
  cp "$stubs_dir/curl.sh" "$STUB_BIN/curl"
  cp "$stubs_dir/sudo.sh" "$STUB_BIN/sudo"
  cp "$stubs_dir/systemctl.sh" "$STUB_BIN/systemctl"
  cp "$stubs_dir/cachix.sh" "$STUB_BIN/cachix"
  chmod +x "$STUB_BIN/installer.sh" "$STUB_BIN/curl" "$STUB_BIN/sudo" "$STUB_BIN/systemctl" "$STUB_BIN/cachix"

  export TEST_TMP STUB_BIN CALL_LOG NIX_PROFILE_BIN LOCAL_BIN_DIR NIX_CONF_DIR PID1_COMM_FILE
  export NIX_BIN="$NIX_PROFILE_BIN/nix"
  export CURL_BIN="$STUB_BIN/curl"
  export SUDO_BIN="$STUB_BIN/sudo"
  export SYSTEMCTL_BIN="$STUB_BIN/systemctl"
  export CACHIX_BIN="$STUB_BIN/cachix"
}

teardown_sandbox() {
  if [ -n "${TEST_TMP:-}" ] && [ -d "$TEST_TMP" ]; then
    rm -rf "$TEST_TMP"
  fi
}
