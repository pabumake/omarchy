# Omarchy Customizer Setup

Reproducible Arch/Omarchy setup with profile-based installation and dotfiles managed by GNU Stow.

## Profiles

- `general`: baseline workstation setup and shared dotfiles.
- `work`: work apps and workflow tooling.
- `security`: BlackArch repository + security tooling.
- `private`: optional private overlays for your personal/workstation packages.

Defaults to `--general` if no profile flag is provided.

## Quick Start

1. Bootstrap prerequisites:
```bash
scripts/bootstrap-prereqs.sh
```

2. Run general setup:
```bash
bin/omarchy-setup
```

3. Run profile-specific setup:
```bash
bin/omarchy-setup --work --security
```

4. Run full setup:
```bash
bin/omarchy-setup --all
```

## CLI

```bash
bin/omarchy-setup [--general] [--work] [--security] [--private] [--all] \
  [--packages-only|--dotfiles-only] [--audit-only] [--dry-run] [--yes] \
  [--secrets-dir <path>] [--backup-dir <path>]
```

```bash
bin/omarchy-audit [--since <timestamp>] [--output-dir <path>] [--format json|md|both]
```

```bash
scripts/backup-current-state.sh [--general|--work|--security|--private|--all] \
  [--profiles <csv>] [--backup-root <path>] [--timestamp <ts>] [--dry-run] [--no-prompt]
```

## Dotfiles and Backups

- Stow packages live in `stow/`.
- Profile-to-stow mapping is defined in `profiles/*/stow-manifest.txt`.
- Existing files are backed up before link operations to `~/.local/state/omarchy-backups/<timestamp>` by default.
- Only dotfiles that would actually change are backed up; unchanged files are replaced with symlinks without backup copies.

Standalone backup only:
```bash
scripts/backup-existing-dotfiles.sh --all
```

Backup current tracked state + snapshot (interactive if no profile passed):
```bash
scripts/backup-current-state.sh
```

Prune dotfiles that are identical to Omarchy defaults:
```bash
scripts/prune-omarchy-default-dotfiles.sh --profiles general
```

This prunes defaults from both `stow/config/.config` and `stow/home` (including `/usr/share/omarchy-nvim/config` for Neovim defaults).

## App Setup Hooks

Profile-specific app setup scripts live in:
- `apps/general/*.sh`
- `apps/work/*.sh`
- `apps/security/*.sh`
- `apps/private/*.sh`

`bin/omarchy-setup` runs these after package installation for each selected profile.

## Audit Output

Default output path: `audit/latest`.

Generated artifacts:
- `packages-installed-since-install.json`
- `packages-removed-since-install.json`
- `explicit-current.json`
- `config-inventory.json`
- `summary.md`

## Private Data

Use a separate private repo for secrets (mounted/provided via `--secrets-dir`).

- Main repo does not store secret material.
- Keep `.secrets/` out of this repository.

See `docs/private-secrets.md`.

## Refresh Package Manifests From This Machine

```bash
scripts/snapshot-packages.sh
```

This updates `profiles/*/packages.*.txt` from the current explicit package set, keeping BlackArch packages in `security`.
It automatically removes Omarchy default packages (from `~/.local/share/omarchy/install/omarchy-base.packages` and `omarchy-other.packages`) so manifests contain only non-default additions.
