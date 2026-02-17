#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

# shellcheck source=lib/log.sh
source "$REPO_ROOT/lib/log.sh"
# shellcheck source=lib/common.sh
source "$REPO_ROOT/lib/common.sh"
# shellcheck source=lib/stow.sh
source "$REPO_ROOT/lib/stow.sh"
# shellcheck source=lib/profiles.sh
source "$REPO_ROOT/lib/profiles.sh"

SETUP_DRY_RUN=0
BACKUP_DIR="$HOME/.local/state/omarchy-backups/$(common::timestamp)"
STOW_BACKUP_COPY_ONLY=0

declare -a profiles=()
PROFILE_SELECTION_RAW=()

while [[ "$#" -gt 0 ]]; do
  case "$1" in
    --general|--work|--security|--private)
      PROFILE_SELECTION_RAW+=("${1#--}")
      shift
      ;;
    --all)
      PROFILE_SELECTION_RAW+=(all)
      shift
      ;;
    --profiles)
      PROFILE_SELECTION_RAW+=("${2:-}")
      shift
      shift
      ;;
    --dry-run)
      SETUP_DRY_RUN=1
      shift
      ;;
    --snapshot-only)
      STOW_BACKUP_COPY_ONLY=1
      shift
      ;;
    --backup-dir)
      BACKUP_DIR="${2:-}"
      shift 2
      ;;
    -h|--help)
      cat <<'USAGE'
Usage: scripts/backup-existing-dotfiles.sh [profiles...] [options]

Profiles:
  --general --work --security --private --all

Options:
  --profiles <csv>
  --backup-dir <path>
  --dry-run
  --snapshot-only
USAGE
      exit 0
      ;;
    *)
      log::die "Unknown argument: $1"
      ;;
  esac
done

if [[ "${#PROFILE_SELECTION_RAW[@]}" -eq 0 ]]; then
  PROFILE_SELECTION_RAW=(general)
fi

expanded_profiles="$(profiles::expand_csv "${PROFILE_SELECTION_RAW[@]}")" || log::die "Invalid profile selection: ${PROFILE_SELECTION_RAW[*]}"

while IFS= read -r profile; do
  [[ -n "$profile" ]] || continue
  profiles+=("$profile")
done <<< "$expanded_profiles"

if [[ "$BACKUP_DIR" != /* ]]; then
  BACKUP_DIR="$REPO_ROOT/$BACKUP_DIR"
fi
if [[ "$SETUP_DRY_RUN" == "1" ]]; then
  log::info "[dry-run] mkdir -p $BACKUP_DIR"
else
  mkdir -p "$BACKUP_DIR"
fi

declare -a stow_packages=()
declare -A seen=()
profile=''
package=''
for profile in "${profiles[@]}"; do
  while IFS= read -r package; do
    [[ -n "$package" ]] || continue
    if [[ -z "${seen[$package]:-}" ]]; then
      stow_packages+=("$package")
      seen[$package]=1
    fi
  done < <(stow::load_packages_from_manifest "$REPO_ROOT/profiles/$profile/stow-manifest.txt")
done

for package in "${stow_packages[@]}"; do
  stow::backup_conflicts_for_package "$REPO_ROOT" "$HOME" "$BACKUP_DIR" "$package"
done

log::info "Backup complete: $BACKUP_DIR"
