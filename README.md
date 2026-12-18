# remote-agent-nix-bootstrap

Declarative Nix bootstrap generator and thin vendor adapters for ephemeral remote AI coding agent Linux VMs.

## Overview

Remote AI coding agent VMs start without Nix and introduce environment-specific constraints:

- **Idempotent Determinate Nix installation**: skips download when `/nix/var/nix/profiles/default/bin/nix` is already executable (such as in a restored filesystem snapshot), otherwise installs Determinate Nix with `install linux --no-confirm` under `systemd` or `install linux --init none --no-confirm` without `systemd`.
- **Non-login `PATH` fix**: symlinks `/nix/var/nix/profiles/default/bin/nix*` into `/usr/local/bin/` so subsequent non-login tool subshells that inherit `__ETC_PROFILE_NIX_SOURCED=1` while resetting `PATH` still resolve `nix`.
- **Declarative `/etc/nix/nix.custom.conf`**: atomically renders `experimental-features`, `max-jobs`, optional `cores`, `cachixCaches`, `extra-substituters`, `extra-trusted-public-keys`, optional `post-build-hook`, and extra lines without embedding secrets; isolates runtime `NIX_GITHUB_TOKEN` into an owner-only (`0600`) `/etc/nix/nix.tokens.conf` included via `!include nix.tokens.conf`.
- **Optional Cachix cache warming**: generates `cachix watch-exec` and Nix `post-build-hook` helpers that push newly built derivations when `CACHIX_AUTH_TOKEN` is set and degrade cleanly to read-only mode when absent.
- **Zero external coupling**: the generated bootstrap script requires only POSIX `sh`, `curl`, and `root` or passwordless `sudo`.

## Packages

Build any generated artifact with `nix build`:

| Output                                           | Description                                                                                   |
| ------------------------------------------------ | --------------------------------------------------------------------------------------------- |
| `packages.<system>.default`                      | Default vendor-agnostic POSIX `sh` bootstrap (`initMode = "auto"`)                            |
| `packages.<system>.remote-nix-bootstrap`         | Alias for `default`                                                                           |
| `packages.<system>.bootstrap-generic`            | Alias for `default`                                                                           |
| `packages.<system>.bootstrap-antigravity`        | Antigravity Project Setup script (`initMode = "systemd"`)                                     |
| `packages.<system>.antigravity-setup`            | Alias for `bootstrap-antigravity`                                                             |
| `packages.<system>.antigravity-environment-json` | Default `.agents/environment.json` template                                                   |
| `packages.<system>.bootstrap-claude-code`        | Claude Code Cloud Setup script (`initMode = "none"`)                                          |
| `packages.<system>.claude-code-session-start`    | `SessionStart` hook exporting Nix `PATH` to `$CLAUDE_ENV_FILE`                                |
| `packages.<system>.claude-code-settings-json`    | `.claude/settings.json` snippet wiring the `SessionStart` hook                                |
| `packages.<system>.cachix-watch-exec`            | Runtime-configurable `cachix watch-exec` wrapper reading `CACHIX_CACHE_NAME` from environment |
| `packages.<system>.cachix-post-build-hook`       | Runtime-configurable Nix `post-build-hook` pushing newly built paths to `$CACHIX_CACHE_NAME`  |

## Library API

```nix
{
  inputs.remote-agent-nix-bootstrap.url = "github:nhooey/remote-agent-nix-bootstrap";

  outputs = { nixpkgs, remote-agent-nix-bootstrap, ... }:
    let
      pkgs = nixpkgs.legacyPackages.x86_64-linux;
    in
    {
      bootstrap = remote-agent-nix-bootstrap.lib.mkRemoteNixBootstrap {
        inherit pkgs;
        initMode = "auto"; # "auto" | "systemd" | "none"
        cachixCaches = [
          {
            name = "my-cache";
            publicKey = "my-cache.cachix.org-1:...";
          }
        ];
        extraSubstituters = [ "https://cache.example.org" ];
        extraTrustedPublicKeys = [ "cache.example.org-1:..." ];
        postBuildHook = "/etc/nix/cachix-post-build-hook.sh"; # optional
        maxJobs = 2;
        cores = 2;
      };
    };
}
```

Available library functions:

- `lib.mkRemoteNixBootstrap`
- `lib.mkAntigravitySetup`
- `lib.mkAntigravityEnvironmentJson`
- `lib.mkClaudeCodeCloudSetup`
- `lib.mkClaudeCodeSessionStartHook`
- `lib.mkClaudeCodeSettingsJson`
- `lib.mkCachixWatchExec`
- `lib.mkCachixPostBuildHook`

## Guides

- [Google Antigravity Remote Agents](docs/antigravity.md)
- [Anthropic Claude Code Cloud](docs/claude-code-cloud.md)
- [Cachix binary cache and remote-VM warming](docs/binary-cache.md)

## Development and checks

```bash
nix fmt
nix flake check
```

`nix flake check` validates formatting (`treefmt`: `nixfmt`, `nixf-diagnose`, `prettier`, `shellcheck`, `shfmt`), zero inline Nix files (`ast-grep`), POSIX `shellcheck -s sh` on generated scripts, `jq` validation on generated JSON adapters, and the stubbed `bats` test suite.
Enter `nix develop .#analysis` (and run `menu`) for the opt-in structural analysis toolchain.

## License

MIT — see [LICENSE](LICENSE).
