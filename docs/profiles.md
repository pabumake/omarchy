# Profile Model

## general

Purpose: shared workstation baseline.

Includes:
- non-default package set from current machine snapshot (Omarchy defaults removed), excluding BlackArch and explicit work-package overrides.
- shared dotfiles via stow packages: `home`, `config` (with defaults pruned via `scripts/prune-omarchy-default-dotfiles.sh`).

## work

Purpose: work-specific applications and workflows.

Includes:
- work package manifests (repo + AUR)
- work dotfiles via stow package: `work`
- app hooks in `apps/work/*.sh`

## security

Purpose: offensive/defensive security stack.

Includes:
- BlackArch packages from current explicit package set.
- optional security-specific dotfiles via stow packages listed in `profiles/security/stow-manifest.txt`.
- app hooks in `apps/security/*.sh`
