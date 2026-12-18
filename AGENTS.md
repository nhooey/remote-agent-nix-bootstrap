# remote-agent-nix-bootstrap

Declarative Nix bootstrap generator and vendor adapters for ephemeral remote AI coding agent Linux VMs.

## Design invariants

- **Standalone template files only**: every script template, JSON adapter template, check script, and test fixture lives as its own file under `templates/`, `scripts/`, or `tests/`.
  Never embed multi-line inline files in `.nix` expressions; `checks.<system>.ast-grep` enforces this.
- **Zero secrets in generated output**: `lib.mkRemoteNixBootstrap` rejects `access-tokens` in `extraConfig`.
  Document vendor-native secret injection (such as Antigravity Network secrets) instead of baking tokens into scripts or `nix.custom.conf`.
- **Zero external UI or session-manager coupling**: keep the core generator and vendor adapters focused strictly on remote VM Nix provisioning.

## Build and test

- `nix fmt`: formats Nix, Markdown, and shell files via `treefmt`.
- `nix flake check`: runs `treefmt`, `ast-grep`, `shellcheck`, `json-validate`, and `bats`.
- `nix develop`: opens a dev shell with `bats`, `jq`, `shellcheck`, and `shfmt`.
- `nix develop .#analysis`: opens the opt-in structural analysis shell (`menu` lists analyzers).
