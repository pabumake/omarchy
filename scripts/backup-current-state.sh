#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

# shellcheck source=lib/log.sh
source "$REPO_ROOT/lib/log.sh"
# shellcheck source=lib/common.sh
source "$REPO_ROOT/lib/common.sh"
# shellcheck source=lib/profiles.sh
source "$REPO_ROOT/lib/profiles.sh"
# shellcheck source=lib/stow.sh
source "$REPO_ROOT/lib/stow.sh"

BACKUP_ROOT="$REPO_ROOT/backups"
RUN_TS="$(common::timestamp)"
DRY_RUN=0
NO_PROMPT=0
PROFILE_SELECTION_RAW=()

usage() {
  cat <<'USAGE'
Usage: scripts/backup-current-state.sh [options]

Profile selection:
  --general --work --security --private --all
  --profiles <csv>     e.g. general,work

Options:
  --backup-root <path> Base backup directory (default: ./backups)
  --timestamp <ts>     Override timestamp folder (default: YYYYmmdd-HHMMSS)
  --dry-run            Show actions without mutating tracked files
  --no-prompt          Fail when no profile is provided instead of prompting
  -h, --help           Show this help
USAGE
}

expand_profiles_checked() {
  local output
  output="$(profiles::expand_csv "$@")" || return 1
  printf '%s\n' "$output"
}

prompt_for_profiles() {
  local input
  local expanded=''
  while true; do
    printf 'Select profiles to back up (general/work/security/private/all, comma-separated): ' >&2
    read -r input || return 1
    [[ -n "$input" ]] || {
      log::warn "No selection provided"
      continue
    }

    if expanded="$(expand_profiles_checked "$input")"; then
      printf '%s\n' "$expanded"
      return 0
    fi
    log::warn "Invalid profile selection: $input"
  done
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
    done < <(stow::load_packages_from_manifest "$REPO_ROOT/profiles/$profile/stow-manifest.txt")
  done
}

sync_stow_package_from_home() {
  local package="$1"
  local package_dir="$REPO_ROOT/stow/$package"
  local file=''
  local rel=''
  local base_name=''
  local src=''
  local synced=0
  local removed=0

  [[ -d "$package_dir" ]] || {
    log::warn "Stow package not found, skipping: $package"
    return 0
  }

  while IFS= read -r -d '' file; do
    rel="${file#${package_dir}/}"
    base_name="$(basename "$file")"

    if [[ "$base_name" == README || "$base_name" == README.* ]]; then
      continue
    fi

    src="$HOME/$rel"

    if [[ -f "$src" ]]; then
      if [[ "$DRY_RUN" == "1" ]]; then
        log::info "[dry-run] sync $src -> $file"
      else
        cp -a "$src" "$file"
      fi
      synced=$((synced + 1))
      continue
    fi

    log::warn "Tracked file missing at source, removing from stow package '$package': $file"
    if [[ "$DRY_RUN" == "1" ]]; then
      log::info "[dry-run] remove $file"
    else
      rm -f "$file"
    fi
    removed=$((removed + 1))
  done < <(find "$package_dir" -type f -print0)

  if [[ "$DRY_RUN" != "1" ]]; then
    find "$package_dir" -type d -empty -delete
  fi

  log::info "Synced stow package '$package' (updated=$synced removed=$removed)"
}

sync_tracked_dotfiles() {
  local -a profiles=("$@")
  local -a packages=()
  local package=''

  while IFS= read -r package; do
    [[ -n "$package" ]] || continue
    packages+=("$package")
  done < <(collect_stow_packages_for_profiles "${profiles[@]}")

  if [[ "${#packages[@]}" -eq 0 ]]; then
    log::warn "No stow packages resolved from selected profiles"
    return 0
  fi

  for package in "${packages[@]}"; do
    sync_stow_package_from_home "$package"
  done
}

snapshot_profile_artifacts() {
  local profile="$1"
  local profile_root="$2"
  local tracked_root="$profile_root/tracked"
  local tracked_profile_root="$tracked_root/profiles/$profile"
  local tracked_stow_root="$tracked_root/stow"
  local state_root="$profile_root/state"
  local audit_root="$profile_root/audit"
  local package=''
  local git_commit=''
  local profile_packages=()

  git_commit="$(git -C "$REPO_ROOT" rev-parse --short HEAD 2>/dev/null || true)"

  if [[ "$DRY_RUN" == "1" ]]; then
    log::info "[dry-run] create snapshot tree for $profile at $profile_root"
  else
    mkdir -p "$tracked_profile_root" "$tracked_stow_root" "$state_root" "$audit_root"
  fi

  for file in packages.pacman.txt packages.aur.txt stow-manifest.txt; do
    src="$REPO_ROOT/profiles/$profile/$file"
    dst="$tracked_profile_root/$file"
    [[ -f "$src" ]] || continue
    if [[ "$DRY_RUN" == "1" ]]; then
      log::info "[dry-run] copy $src -> $dst"
    else
      cp -a "$src" "$dst"
    fi
  done

  while IFS= read -r package; do
    [[ -n "$package" ]] || continue
    profile_packages+=("$package")
  done < <(stow::load_packages_from_manifest "$REPO_ROOT/profiles/$profile/stow-manifest.txt")

  for package in "${profile_packages[@]}"; do
    src="$REPO_ROOT/stow/$package"
    dst="$tracked_stow_root/"
    [[ -d "$src" ]] || continue
    if [[ "$DRY_RUN" == "1" ]]; then
      log::info "[dry-run] copy $src -> $dst"
    else
      cp -a "$src" "$dst"
    fi
  done

  if [[ "$DRY_RUN" == "1" ]]; then
    log::info "[dry-run] run audit into $audit_root"
  else
    "$REPO_ROOT/bin/omarchy-audit" --output-dir "$audit_root" --format both
  fi

  conflict_backup_dir="$state_root/dotfile-conflicts"
  backup_cmd=( "$REPO_ROOT/scripts/backup-existing-dotfiles.sh" "--$profile" --backup-dir "$conflict_backup_dir" --snapshot-only )
  if [[ "$DRY_RUN" == "1" ]]; then
    backup_cmd+=(--dry-run)
  fi
  "${backup_cmd[@]}"

  if [[ "$DRY_RUN" == "1" ]]; then
    log::info "[dry-run] write metadata: $state_root/backup-meta.json"
    return 0
  fi

  jq -n \
    --arg generated_at "$(date -Iseconds)" \
    --arg profile "$profile" \
    --arg timestamp "$RUN_TS" \
    --arg backup_root "$BACKUP_ROOT" \
    --arg repo_root "$REPO_ROOT" \
    --arg host "$(hostname)" \
    --arg user "${USER:-}" \
    --arg git_commit "$git_commit" \
    --argjson dry_run false \
    '{generated_at: $generated_at, profile: $profile, timestamp: $timestamp, backup_root: $backup_root, repo_root: $repo_root, host: $host, user: $user, git_commit: $git_commit, dry_run: $dry_run}' \
    > "$state_root/backup-meta.json"
}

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
      shift 2
      ;;
    --backup-root)
      BACKUP_ROOT="${2:-}"
      shift 2
      ;;
    --timestamp)
      RUN_TS="${2:-}"
      shift 2
      ;;
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    --no-prompt)
      NO_PROMPT=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      log::die "Unknown argument: $1"
      ;;
  esac
done

if [[ "$BACKUP_ROOT" != /* ]]; then
  BACKUP_ROOT="$REPO_ROOT/$BACKUP_ROOT"
fi

declare -a selected_profiles=()
if [[ "${#PROFILE_SELECTION_RAW[@]}" -eq 0 ]]; then
  if [[ "$NO_PROMPT" == "1" ]]; then
    log::die "No profile selected. Pass flags (--general/--work/--security/--private/--all) or remove --no-prompt"
  fi

  while IFS= read -r profile; do
    [[ -n "$profile" ]] || continue
    selected_profiles+=("$profile")
  done < <(prompt_for_profiles)
else
  expanded="$(expand_profiles_checked "${PROFILE_SELECTION_RAW[@]}")" || log::die "Invalid profile selection: ${PROFILE_SELECTION_RAW[*]}"
  while IFS= read -r profile; do
    [[ -n "$profile" ]] || continue
    selected_profiles+=("$profile")
  done <<< "$expanded"
fi

[[ "${#selected_profiles[@]}" -gt 0 ]] || log::die "No valid profiles selected"

profiles_csv="$(IFS=,; printf '%s' "${selected_profiles[*]}")"
log::info "Selected profiles: ${selected_profiles[*]}"
log::info "Backup root: $BACKUP_ROOT"
log::info "Timestamp: $RUN_TS"
log::info "Dry-run mode: $DRY_RUN"

if [[ "$DRY_RUN" == "1" ]]; then
  log::info "[dry-run] refresh selected package manifests"
  "$REPO_ROOT/scripts/snapshot-packages.sh" --profiles "$profiles_csv" --dry-run
  log::info "[dry-run] sync selected stow package files from \$HOME"
  sync_tracked_dotfiles "${selected_profiles[@]}"
  log::info "[dry-run] prune selected stow files identical to defaults"
  "$REPO_ROOT/scripts/prune-omarchy-default-dotfiles.sh" --profiles "$profiles_csv" --dry-run
else
  "$REPO_ROOT/scripts/snapshot-packages.sh" --profiles "$profiles_csv"
  sync_tracked_dotfiles "${selected_profiles[@]}"
  "$REPO_ROOT/scripts/prune-omarchy-default-dotfiles.sh" --profiles "$profiles_csv"
fi

for profile in "${selected_profiles[@]}"; do
  profile_root="$BACKUP_ROOT/$profile/$RUN_TS"
  snapshot_profile_artifacts "$profile" "$profile_root"
  log::info "Profile backup complete: $profile_root"
done

log::info "Backup workflow complete for profiles: ${selected_profiles[*]}"
