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
