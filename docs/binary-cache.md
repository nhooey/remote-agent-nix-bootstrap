# Cachix binary cache and remote-VM warming

Ephemeral remote AI coding agent VMs start fresh on every session with limited CPU and RAM.
Pairing `remote-agent-nix-bootstrap` with a public [Cachix](https://www.cachix.org/) binary cache lets fresh VMs substitute prebuilt `x86_64-linux` derivations over HTTPS with zero read authentication, and optionally warm the cache directly from remote VMs when write credentials are available.

## 1. Configure public Cachix caches in `nix.custom.conf`

Pass `cachixCaches` to `lib.mkRemoteNixBootstrap`, `lib.mkAntigravitySetup`, or `lib.mkClaudeCodeCloudSetup`:

```nix
remote-agent-nix-bootstrap.lib.mkAntigravitySetup {
  inherit pkgs;
  cachixCaches = [
    {
      name = "my-cache";
      publicKey = "my-cache.cachix.org-1:...";
    }
  ];
}
```

This renders `extra-substituters = https://my-cache.cachix.org` and `extra-trusted-public-keys = my-cache.cachix.org-1:...` into `/etc/nix/nix.custom.conf` without embedding any credentials.
Public Cachix caches require no authentication on read, so any fresh VM can substitute prebuilt store paths immediately.

### Runtime configuration via environment variables or SecretSpec

Instead of hardcoding cache names or public keys in Nix code, you can build the generic scripts directly and pass binary cache configuration through environment variables or [SecretSpec](https://secretspec.dev/):

```bash
nix build github:nhooey/remote-agent-nix-bootstrap#bootstrap-antigravity -o env-setup.sh
nix build github:nhooey/remote-agent-nix-bootstrap#cachix-watch-exec -o cachix-watch-exec.sh
nix build github:nhooey/remote-agent-nix-bootstrap#cachix-post-build-hook -o cachix-post-build-hook.sh
```

Supported runtime environment variables for generated bootstrap scripts:

| Variable                        | Purpose                                                                           |
| ------------------------------- | --------------------------------------------------------------------------------- |
| `CACHIX_CACHE_NAME`             | Appends `https://<name>.cachix.org` to `extra-substituters` (and sets push cache) |
| `CACHIX_PUBLIC_KEY`             | Appends the cache public signing key to `extra-trusted-public-keys`               |
| `NIX_EXTRA_SUBSTITUTERS`        | Space-separated substituter URLs (overrides any build-time `extraSubstituters`)   |
| `NIX_EXTRA_TRUSTED_PUBLIC_KEYS` | Space-separated public keys (overrides any build-time `extraTrustedPublicKeys`)   |
| `NIX_POST_BUILD_HOOK`           | Path to a Nix `post-build-hook` script (overrides any build-time `postBuildHook`) |

Example:

```bash
CACHIX_CACHE_NAME="my-cache" \
  CACHIX_PUBLIC_KEY="my-cache.cachix.org-1:..." \
  sh env-setup.sh
```

## 2. Optional remote-VM cache warming

Two generated helpers warm your Cachix cache directly from remote VMs whenever `CACHIX_AUTH_TOKEN` is present in the environment and `cachix` is on `PATH`, while degrading cleanly to read-only mode when either is absent.

### Option A: `cachix watch-exec` wrapper (`lib.mkCachixWatchExec`)

Generate a standalone POSIX `sh` wrapper:

```nix
remote-agent-nix-bootstrap.lib.mkCachixWatchExec {
  inherit pkgs;
  cacheName = "my-cache";
}
```

Use it to wrap build or check commands:

```bash
./cachix-watch-exec.sh nix flake check
```

- When `CACHIX_AUTH_TOKEN` is non-empty and `cachix` is available, the wrapper executes `cachix watch-exec my-cache -- nix flake check`.
- When `CACHIX_AUTH_TOKEN` is unset or empty (or `cachix` is not installed), it runs `nix flake check` directly with zero errors.

### Option B: Nix `post-build-hook` (`lib.mkCachixPostBuildHook`)

Generate the hook script and reference its installed path via `postBuildHook`:

```nix
let
  postBuildHook = remote-agent-nix-bootstrap.lib.mkCachixPostBuildHook {
    inherit pkgs;
    cacheName = "my-cache";
  };
  setup = remote-agent-nix-bootstrap.lib.mkAntigravitySetup {
    inherit pkgs;
    cachixCaches = [
      {
        name = "my-cache";
        publicKey = "my-cache.cachix.org-1:...";
      }
    ];
    postBuildHook = "/etc/nix/cachix-post-build-hook.sh";
  };
in
{ inherit postBuildHook setup; }
```

When Nix builds new derivations, the hook pushes `$OUT_PATHS` to Cachix if `CACHIX_AUTH_TOKEN` is set and `cachix` is available.
If `CACHIX_AUTH_TOKEN` is unset, `cachix` is missing, or a push fails transiently, the hook exits `0` so builds continue in read-only mode.

## 3. Supplying `CACHIX_AUTH_TOKEN` without baking secrets

Never embed `CACHIX_AUTH_TOKEN` or `CACHIX_SIGNING_KEY` in generated scripts or `nix.custom.conf` (`lib.mkRemoteNixBootstrap` rejects them at evaluation time).

### Antigravity Cloud Credentials (recommended)

1. Generate a per-cache scoped Cachix write auth token.
2. Run `/credentials` in `agy --remote-agent` or open **Settings -> Environment** in Antigravity.
3. Add an `HTTP secret (host-scoped)` credential with the following fields:

| Field           | Value                           |
| --------------- | ------------------------------- |
| `Type`          | `HTTP secret (host-scoped)`     |
| `Scope`         | `Global (all projects)`         |
| `Label`         | `Cachix write token`            |
| `Env var`       | `CACHIX_AUTH_TOKEN`             |
| `Allowed hosts` | `cachix.org, app.cachix.org`    |
| `Delivery`      | `bearer`                        |
| `Secret`        | `<per-cache Cachix auth token>` |

The `cachix` CLI pushes to `https://cachix.org/api/v1/cache/<name>/multipart-nar` rather than `app.cachix.org` alone, so `Allowed hosts` must include `cachix.org, app.cachix.org`.
Antigravity injects a non-secret placeholder into `CACHIX_AUTH_TOKEN` inside the VM, and the egress proxy swaps that placeholder for the real secret on outbound `Authorization: Bearer` requests matching `Allowed hosts`.
Because `CACHIX_AUTH_TOKEN` is populated automatically by Antigravity, `cachix push`, `cachix watch-exec`, and the generated wrappers work out of the box with no manual dummy environment variable needed.

### Claude Code Cloud

Add `my-cache.cachix.org` (and `cachix.org` and `app.cachix.org` if warming from the VM) to **Limited -> Allowed domains**.
Provide `CACHIX_AUTH_TOKEN` as an environment secret only when you want the VM to push newly built paths; leave it unset for read-only substitution.

### SecretSpec (local or self-hosted environments)

For local workstations or self-hosted runners managed with [SecretSpec](https://secretspec.dev/), declare your binary cache coordinates and optional write token in `secretspec.toml`:

```toml
[project]
name = "my-project"
revision = "1.0"

[profiles.default.CACHIX_CACHE_NAME]
description = "Public Cachix cache name"
required = false

[profiles.default.CACHIX_PUBLIC_KEY]
description = "Public Cachix signing key for nix.custom.conf"
required = false

[profiles.default.CACHIX_AUTH_TOKEN]
description = "Scoped Cachix write token for optional binary cache warming"
required = false
```

Run bootstrap or build commands under `secretspec run -- ./cachix-watch-exec.sh nix flake check` when pushing, or run without `CACHIX_AUTH_TOKEN` for read-only substitution.
