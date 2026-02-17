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
- security-specific dotfiles via stow package: `security`.
- app hooks in `apps/security/*.sh`

## private

Purpose: private overlays for personal/workstation customization.

Includes:
- private package manifests and optional stow package `private`.
- no secrets in this repository.
- app hooks in `apps/private/*.sh`
