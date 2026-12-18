# Google Antigravity Remote Agents

Google Antigravity Remote Agent VMs run Ubuntu 24.04 `x86_64` with full `systemd` (PID 1) and passwordless `sudo`, starting fresh on every remote conversation.

## 1. Generate the Project Setup script

```bash
nix build github:nhooey/remote-agent-nix-bootstrap#bootstrap-antigravity -o env-setup.sh
```

Paste the generated script into your Antigravity Project Setup script (`/home/antigravity/env-setup.sh`).
It runs Determinate Nix with `initMode = "systemd"` (`install linux --no-confirm`), symlinks `/nix/var/nix/profiles/default/bin/nix*` into `/usr/local/bin/` so non-login subshells always resolve `nix`, writes `/etc/nix/nix.custom.conf`, and restarts `nix-daemon`.

## 2. Optional per-repo `.agents/environment.json`

To declare setup per repository, generate `.agents/environment.json`:

```bash
nix build github:nhooey/remote-agent-nix-bootstrap#antigravity-environment-json -o .agents/environment.json
```

Or render a custom command with `lib.mkAntigravityEnvironmentJson`:

```nix
remote-agent-nix-bootstrap.lib.mkAntigravityEnvironmentJson {
  inherit pkgs;
  installCommand = "sh /home/antigravity/env-setup.sh";
  terminals = [ ];
}
```

## 3. Avoid GitHub API HTTP 403 rate limits with Cloud Credentials

Unauthenticated `github:` flake fetches from shared cloud egress IPs frequently fail with HTTP 403 (`API rate limit exceeded`).
Do **not** bake a GitHub PAT into `nix.custom.conf` or plaintext VM environment variables.

Instead, configure an `HTTP secret (host-scoped)` Cloud Credential via `/credentials` in `agy --remote-agent` or **Settings -> Environment** in Antigravity:

| Field           | Value                                                                             |
| --------------- | --------------------------------------------------------------------------------- |
| `Type`          | `HTTP secret (host-scoped)`                                                       |
| `Scope`         | `Global (all projects)`                                                           |
| `Label`         | `Nix GitHub API`                                                                  |
| `Env var`       | `NIX_GITHUB_TOKEN`                                                                |
| `Allowed hosts` | `api.github.com`                                                                  |
| `Delivery`      | `header`                                                                          |
| `Header name`   | `Authorization`                                                                   |
| `Header prefix` | `token`                                                                           |
| `Secret`        | Fine-grained GitHub PAT with read-only public repository access (or needed scope) |

Antigravity injects a non-secret placeholder into `NIX_GITHUB_TOKEN` inside the VM, and the egress proxy swaps that placeholder for the real secret on outbound `Authorization: token` requests matching `Allowed hosts`.
At runtime, `bootstrap-antigravity` automatically writes `access-tokens = github.com=$NIX_GITHUB_TOKEN` into an owner-only (`0600`) `/etc/nix/nix.tokens.conf` included from `/etc/nix/nix.custom.conf` via `!include nix.tokens.conf`, using only the non-secret proxy placeholder.
That allows `nix flake metadata github:...`, `nix flake update`, and `nix run github:...` to authenticate at 5,000 req/hr with zero real PAT in the VM.

> [!NOTE]
> Determinate Nix's `github:` fetcher sends `Authorization: token <tok>`, which a `Delivery: bearer` HTTP secret does not swap and therefore returns HTTP 401.
> Keep `NIX_GITHUB_TOKEN` on `Delivery: header` with `Header name: Authorization` and `Header prefix: token` for Nix, and configure a separate `GITHUB_TOKEN` credential with `Delivery: bearer` if CLI tools in the VM need `Authorization: Bearer`.

## 4. Binary cache reads and remote-VM warming with Cachix

Configure public Cachix caches with `cachixCaches` in `lib.mkAntigravitySetup` so fresh VMs substitute prebuilt `x86_64-linux` store paths over HTTPS with zero read authentication.
To warm the cache directly from remote VMs without exposing a write token in the VM environment, add a second Antigravity Cloud Credential (`HTTP secret (host-scoped)`) with `Env var: CACHIX_AUTH_TOKEN`, `Allowed hosts: cachix.org, app.cachix.org`, and `Delivery: bearer`, then use `lib.mkCachixWatchExec` or `lib.mkCachixPostBuildHook`.
Because Antigravity populates `CACHIX_AUTH_TOKEN` with a non-secret placeholder automatically and swaps it at the egress proxy, `cachix push` and `cachix watch-exec` work out of the box without setting a manual dummy environment variable.
See [Cachix binary cache and remote-VM warming](binary-cache.md) for the full configuration and SecretSpec examples.

## 5. Verification checklist on a fresh remote VM

On a fresh remote conversation:

```bash
nix --version
nix eval --expr '1 + 1'
nix flake metadata github:NixOS/nixpkgs/nixos-unstable
```

## 6. Headless runs (`agy -p`) and remote orchestration (`agy acp`)

- **Headless prompt runs (`agy -p`):** `agy -p` runs non-interactively and auto-denies any unapproved `Ask` tool rather than hanging on a prompt.
  Remote headless runs therefore require explicit `permissions.allow` rules in settings, `--mode auto`, or `--dangerously-skip-permissions` so tool calls do not silently fail.
- **Agent Client Protocol (`agy acp`):** `agy acp` exposes a structured JSON-RPC protocol for external and remote orchestration.
  Use `agy acp` when an external controller needs typed session lifecycle, tool-approval, and streaming events instead of parsing stdout from `agy -p`.
