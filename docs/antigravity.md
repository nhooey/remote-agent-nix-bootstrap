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

## 3. Avoid GitHub API HTTP 403 rate limits with a Network secret

Unauthenticated `github:` flake fetches from shared cloud egress IPs frequently fail with HTTP 403 (`API rate limit exceeded`).
Do **not** bake a GitHub PAT into `nix.custom.conf` or plaintext VM environment variables.

Instead, configure a Network secret in Antigravity:

1. Create a fine-grained GitHub Personal Access Token with read-only public repository access (or the minimum scopes needed for your repositories).
2. Open **Settings -> Environment -> Network secrets** in Antigravity.
3. Add a Network secret scoped to host `api.github.com` with header `Authorization: Bearer <token>`.

The Antigravity egress proxy attaches the header only to outbound `https://api.github.com` requests, keeping the token out of the VM environment while allowing `nix flake metadata`, `nix develop`, and `nix flake check` to fetch `github:` inputs reliably.

## 4. Binary cache reads and remote-VM warming with Cachix

Configure public Cachix caches with `cachixCaches` in `lib.mkAntigravitySetup` so fresh VMs substitute prebuilt `x86_64-linux` store paths over HTTPS with zero read authentication.
To warm the cache directly from remote VMs without exposing a write token in the VM environment, add a second Antigravity Network secret scoped to `app.cachix.org` (`Authorization: Bearer <token>`) and use `lib.mkCachixWatchExec` or `lib.mkCachixPostBuildHook`.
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
