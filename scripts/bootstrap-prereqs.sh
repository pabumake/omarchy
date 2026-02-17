#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

# shellcheck source=lib/log.sh
source "$REPO_ROOT/lib/log.sh"
# shellcheck source=lib/sudo.sh
source "$REPO_ROOT/lib/sudo.sh"

SETUP_DRY_RUN=0
AUTO_YES=0

while [[ "$#" -gt 0 ]]; do
  case "$1" in
    --dry-run) SETUP_DRY_RUN=1; shift ;;
    --yes) AUTO_YES=1; shift ;;
    -h|--help)
      cat <<'USAGE'
Usage: scripts/bootstrap-prereqs.sh [--dry-run] [--yes]

Installs prerequisites for this repository:
- git
- base-devel
- jq
- stow
- yay (if missing)
USAGE
      exit 0
      ;;
    *)
      log::error "Unknown argument: $1"
      exit 1
      ;;
  esac
done

log::info "Bootstrapping prerequisites"
sudo::ensure_session
sudo::run pacman -S --needed --noconfirm git base-devel jq stow

if ! command -v yay >/dev/null 2>&1; then
  log::warn "yay not detected; installing from AUR"

  if [[ "$SETUP_DRY_RUN" == "1" ]]; then
    log::info "[dry-run] git clone https://aur.archlinux.org/yay.git /tmp/yay && (cd /tmp/yay && makepkg -si --noconfirm)"
    exit 0
  fi

  tmp_dir="$(mktemp -d)"
  trap 'rm -rf "$tmp_dir"' EXIT
  git clone https://aur.archlinux.org/yay.git "$tmp_dir/yay"
  (
    cd "$tmp_dir/yay"
    makepkg -si --noconfirm
  )
else
  log::info "yay is already installed"
fi

log::info "Prerequisite bootstrap complete"
