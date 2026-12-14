# Anthropic Claude Code Cloud

Anthropic Claude Code Cloud runs a `root` Setup script and snapshots the VM filesystem when setup finishes within the ~5-minute snapshot window.
Snapshots preserve files on disk but do **not** preserve running daemons such as `nix-daemon`, and subsequent non-login Bash tool calls need Nix on `PATH`.

## 1. Generate the Cloud Setup script

```bash
nix build github:nhooey/remote-agent-nix-bootstrap#bootstrap-claude-code -o claude-code-cloud-setup.sh
```

Paste the generated script into the Claude Code Cloud environment Setup script.
It uses `initMode = "none"` (`install linux --init none --no-confirm`) so Nix installs cleanly inside the ~5-minute snapshot window and works on restored snapshots without a background `nix-daemon`.
It also symlinks `/nix/var/nix/profiles/default/bin/nix*` into `/usr/local/bin/` and writes `/etc/nix/nix.custom.conf`.

## 2. Wire the `SessionStart` hook

Generate the standalone hook script and `.claude/settings.json` snippet:

```bash
nix build github:nhooey/remote-agent-nix-bootstrap#claude-code-session-start -o .claude/hooks/nix-session-start.sh
nix build github:nhooey/remote-agent-nix-bootstrap#claude-code-settings-json -o .claude/settings.json
```

The hook checks `[ "${CLAUDE_CODE_REMOTE:-}" = "true" ]` so it is a no-op on local workstations, and idempotently appends `export PATH="/nix/var/nix/profiles/default/bin:/usr/local/bin:$PATH"` to `$CLAUDE_ENV_FILE`.

Note that `SessionStart` hooks in `.claude/settings.json` are scoped to the repository containing `.claude/`.

## 3. Network allowlist

Under **Limited -> Allowed domains**, add:

- `install.determinate.systems`
- Any binary cache host configured in `cachixCaches` or `extraSubstituters` (for example `cache.nixos.org` or `<cache>.cachix.org`, plus `cachix.org` and `app.cachix.org` if warming Cachix from the VM — see [Cachix binary cache and remote-VM warming](binary-cache.md))

## 4. Known limitation: unattached-repo GitHub proxy HTTP 403

On Anthropic-hosted Claude Code Cloud VMs, outbound GitHub requests route through a GitHub proxy that returns **HTTP 403** for any GitHub repository not attached to the current session — including public repositories such as `NixOS/nixpkgs` and `hercules-ci/flake-parts`.

Because standard `github:` flake inputs fetch unattached public repositories, `nix flake check` or `nix develop` on flakes with `github:` inputs will fail with HTTP 403 on Anthropic-hosted VMs.

Recommended alternatives for flake-heavy Nix repositories:

1. **Mirrored tarballs**: mirror inputs on an allowed non-GitHub host (such as `channels.nixos.org` or FlakeHub) when hosted VMs must evaluate flakes directly.
2. **Self-hosted environment or Remote Control**: run Nix evaluations on a self-hosted Linux environment or via Remote Control to a machine with direct GitHub access.
