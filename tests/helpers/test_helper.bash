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

  cat >"$STUB_BIN/curl" <<'STUB'
#!/bin/sh
set -eu
printf 'curl %s\n' "$*" >>"$CALL_LOG"
out=""
while [ "$#" -gt 0 ]; do
  if [ "$1" = "-o" ]; then
    out="$2"
    shift 2
    continue
  fi
  shift
done
cat >"$out" <<'INSTALLER'
#!/bin/sh
set -eu
printf 'installer %s\n' "$*" >>"$CALL_LOG"
mkdir -p "$NIX_PROFILE_BIN"
printf '#!/bin/sh\necho nix-stub\n' >"$NIX_PROFILE_BIN/nix"
printf '#!/bin/sh\necho nix-build-stub\n' >"$NIX_PROFILE_BIN/nix-build"
chmod +x "$NIX_PROFILE_BIN/nix" "$NIX_PROFILE_BIN/nix-build"
INSTALLER
chmod +x "$out"
STUB

  cat >"$STUB_BIN/sudo" <<'STUB'
#!/bin/sh
set -eu
printf 'sudo %s\n' "$*" >>"$CALL_LOG"
exec "$@"
STUB

  cat >"$STUB_BIN/systemctl" <<'STUB'
#!/bin/sh
set -eu
printf 'systemctl %s\n' "$*" >>"$CALL_LOG"
STUB

  cat >"$STUB_BIN/cachix" <<'STUB'
#!/bin/sh
set -eu
printf 'cachix %s\n' "$*" >>"$CALL_LOG"
if [ "${CACHIX_STUB_FAIL:-0}" = "1" ]; then
  exit 1
fi
if [ "${1:-}" = "watch-exec" ]; then
  shift 2
  if [ "${1:-}" = "--" ]; then
    shift
  fi
  exec "$@"
fi
if [ "${1:-}" = "push" ]; then
  while IFS= read -r path; do
    printf 'cachix-push-path %s\n' "$path" >>"$CALL_LOG"
  done
fi
STUB

  chmod +x "$STUB_BIN/curl" "$STUB_BIN/sudo" "$STUB_BIN/systemctl" "$STUB_BIN/cachix"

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
