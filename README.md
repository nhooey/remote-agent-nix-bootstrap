# remote-agent-nix-bootstrap

Declarative Nix bootstrap generator and thin vendor adapters for ephemeral remote AI coding agent Linux VMs.

## Overview

Remote AI coding agent VMs start without Nix and introduce environment-specific constraints:

- **Idempotent Determinate Nix installation**: skips download when `/nix/var/nix/profiles/default/bin/nix` is already executable (such as in a restored filesystem snapshot), otherwise installs Determinate Nix with `install linux --no-confirm` under `systemd` or `install linux --init none --no-confirm` without `systemd`.
- **Non-login `PATH` fix**: symlinks `/nix/var/nix/profiles/default/bin/nix*` into `/usr/local/bin/` so subsequent non-login tool subshells that inherit `__ETC_PROFILE_NIX_SOURCED=1` while resetting `PATH` still resolve `nix`.
- **Declarative `/etc/nix/nix.custom.conf`**: renders `experimental-features`, `max-jobs`, `cores`, `extra-substituters`, `extra-trusted-public-keys`, and extra lines without embedding secrets.
- **Zero external coupling**: the generated bootstrap script requires only POSIX `sh`, `curl`, and `root` or passwordless `sudo`.

## Packages

Build any generated artifact with `nix build`:

| Output                                           | Description                                                        |
| ------------------------------------------------ | ------------------------------------------------------------------ |
| `packages.<system>.default`                      | Default vendor-agnostic POSIX `sh` bootstrap (`initMode = "auto"`) |
| `packages.<system>.remote-nix-bootstrap`         | Alias for `default`                                                |
| `packages.<system>.bootstrap-generic`            | Alias for `default`                                                |
| `packages.<system>.bootstrap-antigravity`        | Antigravity Project Setup script (`initMode = "systemd"`)          |
| `packages.<system>.antigravity-setup`            | Alias for `bootstrap-antigravity`                                  |
| `packages.<system>.antigravity-environment-json` | Default `.agents/environment.json` template                        |
| `packages.<system>.bootstrap-claude-code`        | Claude Code Cloud Setup script (`initMode = "none"`)               |
| `packages.<system>.claude-code-session-start`    | `SessionStart` hook exporting Nix `PATH` to `$CLAUDE_ENV_FILE`     |
| `packages.<system>.claude-code-settings-json`    | `.claude/settings.json` snippet wiring the `SessionStart` hook     |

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
        extraSubstituters = [ "https://cache.example.org" ];
        extraTrustedPublicKeys = [ "cache.example.org-1:..." ];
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

## Vendor guides

- [Google Antigravity Remote Agents](docs/antigravity.md)
- [Anthropic Claude Code Cloud](docs/claude-code-cloud.md)

## Development and checks

```bash
nix fmt
nix flake check
```

`nix flake check` validates formatting (`treefmt`: `nixfmt`, `prettier`, `shellcheck`, `shfmt`), zero inline Nix files (`no-inline-nix-files`), POSIX `shellcheck -s sh` on generated scripts, `jq` validation on generated JSON adapters, and the stubbed `bats` test suite.

## License

MIT — see [LICENSE](LICENSE).
