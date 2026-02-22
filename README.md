# Omarchy Customizer Setup

Reproducible Arch/Omarchy setup with profile-based package installation and dotfiles managed by GNU Stow.

## What `bin/omarchy-setup` Does

1. Resolves selected profiles (`general`, `work`, `security`), defaulting to `general`.
2. Installs package manifests for each selected profile.
3. Runs profile app hooks from `apps/<profile>/*.sh`.
4. Applies dotfiles from stow packages listed in `profiles/<profile>/stow-manifest.txt` (with automatic backup of conflicts).
5. Runs `bin/omarchy-audit` and writes reports to `audit/latest` by default.

## Requirements Before First Run

- Arch-based system with `pacman` and `/var/log/pacman.log`.
- User account with sudo privileges.
- Internet access for `pacman`/AUR installs.
- Run commands from repository root.

Install prerequisites:

```bash
scripts/bootstrap-prereqs.sh
```

This installs `git`, `base-devel`, `jq`, `stow`, and `yay` (if missing).

## Repository Setup Checklist

Use this quick check before your first run:

```bash
for p in bin/omarchy-setup bin/omarchy-audit lib profiles stow apps scripts docs; do
  test -e "$p" || echo "Missing: $p"
done
```

If the command prints nothing, the repo has the required setup structure.

## Profiles

- `general`: baseline workstation setup and shared dotfiles.
- `work`: work apps and workflow tooling.
- `security`: BlackArch repository + security tooling.

Defaults to `--general` when no profile flag is provided.

## Quick Start

1. Dry-run everything:

```bash
bin/omarchy-setup --all --dry-run
```

2. Run baseline setup:

```bash
bin/omarchy-setup
```

3. Run selected profiles:

```bash
bin/omarchy-setup --work --security
```

4. Run all profiles:

```bash
bin/omarchy-setup --all
```

## CLI

```bash
bin/omarchy-setup [--general] [--work] [--security] [--all] \
  [--packages-only|--dotfiles-only] [--audit-only] [--dry-run] [--restow] [--yes] \
  [--backup-dir <path>]
```

```bash
bin/omarchy-audit [--since <timestamp>] [--output-dir <path>] [--format json|md|both]
```

```bash
scripts/backup-current-state.sh [--general|--work|--security|--all] \
  [--profiles <csv>] [--backup-root <path>] [--timestamp <ts>] [--dry-run] [--no-prompt]
```

## Dotfiles and Backups

- Stow packages live in `stow/`.
- Profile-to-stow mapping is defined in `profiles/*/stow-manifest.txt`.
- Existing files are backed up before link operations to `~/.local/state/omarchy-backups/<timestamp>` by default.
- Only dotfiles that would actually change are backed up; unchanged files are replaced with symlinks without backup copies.
- Setup applies dotfiles in overlay mode by default (`stow --stow`), so unmanaged defaults are not removed.
- Use `--restow` only if you intentionally want destructive synchronization (`stow --restow`).
- `general` and `work` include stow packages by default.
- `security` stow manifest is intentionally empty by default; add package names only when you actually add `stow/<package>/...` files.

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

`bin/omarchy-setup` runs these after package installation for each selected profile.

## Audit Output

Default output path: `audit/latest`.

Generated artifacts:

- `packages-installed-since-install.json`
- `packages-removed-since-install.json`
- `explicit-current.json`
- `config-inventory.json`
- `summary.md`

## Refresh Package Manifests From This Machine

```bash
scripts/snapshot-packages.sh
```

This updates `profiles/*/packages.*.txt` from the current explicit package set, keeping BlackArch packages in `security`.
It automatically removes Omarchy default packages (from `~/.local/share/omarchy/install/omarchy-base.packages` and `omarchy-other.packages`) so manifests contain only non-default additions.
