#!/bin/sh
set -eu
printf 'installer %s\n' "$*" >>"$CALL_LOG"
mkdir -p "$NIX_PROFILE_BIN"
printf '#!/bin/sh\necho nix-stub\n' >"$NIX_PROFILE_BIN/nix"
printf '#!/bin/sh\necho nix-build-stub\n' >"$NIX_PROFILE_BIN/nix-build"
chmod +x "$NIX_PROFILE_BIN/nix" "$NIX_PROFILE_BIN/nix-build"
