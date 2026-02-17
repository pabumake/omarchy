#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

# shellcheck source=lib/common.sh
source "$REPO_ROOT/lib/common.sh"
# shellcheck source=lib/profiles.sh
source "$REPO_ROOT/lib/profiles.sh"

OMARCHY_CONFIG_ROOT="${OMARCHY_PATH:-$HOME/.local/share/omarchy}/config"
OMARCHY_NVIM_CONFIG_ROOT="${OMARCHY_NVIM_CONFIG_ROOT:-/usr/share/omarchy-nvim/config}"
OMARCHY_DEFAULT_ROOT="${OMARCHY_PATH:-$HOME/.local/share/omarchy}/default"
STOW_ROOT="$REPO_ROOT/stow"
DRY_RUN=0
PROFILE_SELECTION_RAW=()

usage() {
  cat <<'USAGE'
Usage: scripts/prune-omarchy-default-dotfiles.sh [options]

Remove stow-tracked files that are byte-identical to Omarchy defaults.

Options:
  --profiles <csv>  Profile selection: general,work,security,private,all (default: all)
  --dry-run         Show what would be removed
  --help            Show this help
USAGE
}

resolve_home_default() {
  local rel="$1"
  local candidate=''

  case "$rel" in
    .bashrc) candidate="$OMARCHY_DEFAULT_ROOT/bashrc" ;;
    .XCompose) candidate="$OMARCHY_DEFAULT_ROOT/xcompose" ;;
    .bash_profile) candidate="/etc/skel/.bash_profile" ;;
    .profile) candidate="/etc/skel/.profile" ;;
  esac

  if [[ -n "$candidate" && -f "$candidate" ]]; then
    printf '%s\n' "$candidate"
  fi
}

collect_stow_packages_for_profiles() {
  local profile=''
  local package=''
  local -A seen=()

  for profile in "$@"; do
    while IFS= read -r package; do
      [[ -n "$package" ]] || continue
      if [[ -z "${seen[$package]:-}" ]]; then
        printf '%s\n' "$package"
        seen[$package]=1
      fi
    done < <(common::list_from_file "$REPO_ROOT/profiles/$profile/stow-manifest.txt")
  done
}

while [[ "$#" -gt 0 ]]; do
  case "$1" in
    --profiles)
      PROFILE_SELECTION_RAW+=("${2:-}")
      shift 2
      ;;
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    --help|-h)
      usage
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      exit 1
      ;;
  esac
done

if [[ ! -d "$STOW_ROOT" ]]; then
  echo "Missing stow directory: $STOW_ROOT" >&2
  exit 1
fi

if [[ ! -d "$OMARCHY_CONFIG_ROOT" ]]; then
  echo "Missing Omarchy default config directory: $OMARCHY_CONFIG_ROOT" >&2
  exit 1
fi

if [[ ! -d "$OMARCHY_DEFAULT_ROOT" ]]; then
  echo "Warning: Omarchy default directory not found: $OMARCHY_DEFAULT_ROOT" >&2
fi

if [[ ! -d "$OMARCHY_NVIM_CONFIG_ROOT" ]]; then
  echo "Warning: Omarchy nvim defaults not found: $OMARCHY_NVIM_CONFIG_ROOT" >&2
fi

if [[ "${#PROFILE_SELECTION_RAW[@]}" -eq 0 ]]; then
  PROFILE_SELECTION_RAW=(all)
fi

declare -a selected_profiles=()
expanded_profiles="$(profiles::expand_csv "${PROFILE_SELECTION_RAW[@]}")" || {
  echo "Invalid profile selection: ${PROFILE_SELECTION_RAW[*]}" >&2
  exit 1
}

while IFS= read -r profile; do
  [[ -n "$profile" ]] || continue
  selected_profiles+=("$profile")
done <<< "$expanded_profiles"

[[ "${#selected_profiles[@]}" -gt 0 ]] || {
  echo "No valid profiles selected" >&2
  exit 1
}

declare -a selected_packages=()
while IFS= read -r package; do
  [[ -n "$package" ]] || continue
  selected_packages+=("$package")
done < <(collect_stow_packages_for_profiles "${selected_profiles[@]}")

removed=0
kept_changed=0
kept_no_default=0
default_hits_main=0
default_hits_nvim=0
default_hits_home=0

package=''
for package in "${selected_packages[@]}"; do
  package_dir="$STOW_ROOT/$package"
  [[ -d "$package_dir" ]] || continue

  while IFS= read -r -d '' file; do
    rel="${file#${package_dir}/}"
    default_file=''
    default_source=''

    if [[ "$rel" == .config/* ]]; then
      config_rel="${rel#.config/}"
      if [[ -f "$OMARCHY_CONFIG_ROOT/$config_rel" ]]; then
        default_file="$OMARCHY_CONFIG_ROOT/$config_rel"
        default_source='omarchy'
        default_hits_main=$((default_hits_main + 1))
      elif [[ "$config_rel" == nvim/* && -f "$OMARCHY_NVIM_CONFIG_ROOT/${config_rel#nvim/}" ]]; then
        default_file="$OMARCHY_NVIM_CONFIG_ROOT/${config_rel#nvim/}"
        default_source='omarchy-nvim'
        default_hits_nvim=$((default_hits_nvim + 1))
      fi
    elif [[ "$rel" == .* ]]; then
      default_file="$(resolve_home_default "$rel" || true)"
      if [[ -n "$default_file" ]]; then
        default_source='home-default'
        default_hits_home=$((default_hits_home + 1))
      fi
    fi

    if [[ -n "$default_file" ]]; then
      if cmp -s "$file" "$default_file"; then
        if [[ "$DRY_RUN" == "1" ]]; then
          echo "[dry-run] remove identical ($default_source): $package/$rel"
        else
          rm -f "$file"
        fi
        removed=$((removed + 1))
      else
        kept_changed=$((kept_changed + 1))
      fi
    else
      kept_no_default=$((kept_no_default + 1))
    fi
  done < <(find "$package_dir" -type f -print0)
done

if [[ "$DRY_RUN" != "1" ]]; then
  for package in "${selected_packages[@]}"; do
    package_dir="$STOW_ROOT/$package"
    [[ -d "$package_dir" ]] || continue
    find "$package_dir" -type d -empty -delete
  done
fi

echo "prune summary: removed=$removed kept_changed=$kept_changed kept_no_default=$kept_no_default defaults_main=$default_hits_main defaults_nvim=$default_hits_nvim defaults_home=$default_hits_home profiles=${selected_profiles[*]}"
