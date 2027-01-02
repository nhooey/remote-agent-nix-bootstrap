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
cp "$(dirname "$0")/installer.sh" "$out"
chmod +x "$out"
