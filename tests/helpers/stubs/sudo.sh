#!/bin/sh
set -eu
printf 'sudo %s\n' "$*" >>"$CALL_LOG"
exec "$@"
