#!/bin/sh
set -eu
printf 'systemctl %s\n' "$*" >>"$CALL_LOG"
