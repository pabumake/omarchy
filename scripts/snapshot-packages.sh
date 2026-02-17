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

DRY_RUN=0
PROFILE_SELECTION_RAW=()

usage() {
  cat <<'USAGE'
Usage: scripts/snapshot-packages.sh [options]

Options:
  --profiles <csv>  Profile selection: general,work,security,private,all (default: all)
  --dry-run         Show planned changes without writing manifests
  -h, --help        Show this help
USAGE
}

common_sort_unique() {
  sort -u "$1" -o "$1"
}

collect_omarchy_default_packages() {
  local output_file="$1"
  local omarchy_root="${OMARCHY_PATH:-$HOME/.local/share/omarchy}"
  local base_file="$omarchy_root/install/omarchy-base.packages"
  local other_file="$omarchy_root/install/omarchy-other.packages"
  local tmp_file
  tmp_file="$(mktemp)"

  : > "$tmp_file"

  if [[ -f "$base_file" ]]; then
    awk '
      {
        gsub(/^[ \t]+|[ \t]+$/, "", $0)
        if ($0 == "" || $0 ~ /^#/) next
        print $0
      }
    ' "$base_file" >> "$tmp_file"
  fi

  if [[ -f "$other_file" ]]; then
    awk '
      {
        gsub(/^[ \t]+|[ \t]+$/, "", $0)
        if ($0 == "" || $0 ~ /^#/) next
        print $0
      }
    ' "$other_file" >> "$tmp_file"
  fi

  # Additional defaults installed by Omarchy scripts but not always listed in package files.
  printf '%s\n' "omarchy-keyring" >> "$tmp_file"

  # Handle common renamed package names across Omarchy versions.
  if grep -qx 'nvim' "$tmp_file"; then
    printf '%s\n' "neovim" >> "$tmp_file"
  fi

  common_sort_unique "$tmp_file"
  cp "$tmp_file" "$output_file"
  rm -f "$tmp_file"
}

profile_selected() {
  local needle="$1"
  shift
  common::contains "$needle" "$@"
}

write_manifest_file() {
  local src_file="$1"
  local dst_file="$2"

  if [[ "$DRY_RUN" == "1" ]]; then
    log::info "[dry-run] update $dst_file from computed snapshot"
    return 0
  fi

  cp "$src_file" "$dst_file"
}

truncate_manifest_file() {
  local dst_file="$1"

  if [[ "$DRY_RUN" == "1" ]]; then
    log::info "[dry-run] truncate $dst_file"
    return 0
  fi

  : > "$dst_file"
}

main() {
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
      -h|--help)
        usage
        exit 0
        ;;
      *)
        log::die "Unknown argument: $1"
        ;;
    esac
  done

  if [[ "${#PROFILE_SELECTION_RAW[@]}" -eq 0 ]]; then
    PROFILE_SELECTION_RAW=(all)
  fi

  local expanded_profiles
  expanded_profiles="$(profiles::expand_csv "${PROFILE_SELECTION_RAW[@]}")" || log::die "Invalid profile selection: ${PROFILE_SELECTION_RAW[*]}"

  local -a selected_profiles=()
  while IFS= read -r profile; do
    [[ -n "$profile" ]] || continue
    selected_profiles+=("$profile")
  done <<< "$expanded_profiles"

  [[ "${#selected_profiles[@]}" -gt 0 ]] || log::die "No valid profiles selected"

  local tmp_dir
  tmp_dir="$(mktemp -d)"
  trap 'rm -rf "${tmp_dir:-}"' EXIT

  local explicit_repo="$tmp_dir/repo.txt"
  local explicit_aur="$tmp_dir/aur.txt"
  local blackarch_all="$tmp_dir/blackarch_all.txt"
  local security_repo="$tmp_dir/security_repo.txt"
  local general_repo="$tmp_dir/general_repo.txt"
  local work_repo="$tmp_dir/work_repo.txt"
  local work_aur="$tmp_dir/work_aur.txt"
  local security_aur="$tmp_dir/security_aur.txt"
  local omarchy_defaults="$tmp_dir/omarchy_defaults.txt"
  local explicit_repo_custom="$tmp_dir/repo_custom_only.txt"
  local explicit_aur_custom="$tmp_dir/aur_custom_only.txt"

  pacman -Qqen | sort -u > "$explicit_repo"
  pacman -Qqem | sort -u > "$explicit_aur"
  collect_omarchy_default_packages "$omarchy_defaults"

  # Keep only packages that are not part of Omarchy's default baseline.
  grep -vxFf "$omarchy_defaults" "$explicit_repo" > "$explicit_repo_custom" || true
  grep -vxFf "$omarchy_defaults" "$explicit_aur" > "$explicit_aur_custom" || true

  if pacman -Slq blackarch >/dev/null 2>&1; then
    pacman -Slq blackarch | sort -u > "$blackarch_all"
    comm -12 "$explicit_repo_custom" "$blackarch_all" > "$security_repo"
  else
    : > "$blackarch_all"
    : > "$security_repo"
  fi

  cat > "$work_repo" <<'WORK_REPO'
freerdp
openvpn
remmina
WORK_REPO

  cat > "$work_aur" <<'WORK_AUR'
cato-client-bin
dnslookup-bin
keeper-password-manager
microsoft-edge-stable-bin
outlook-for-linux-bin
powershell-bin
teams-for-linux-bin
yubico-authenticator
zen-browser-bin
WORK_AUR

  comm -23 "$explicit_repo_custom" "$security_repo" > "$general_repo"

  # Keep work repo packages out of general
  grep -vxFf "$work_repo" "$general_repo" > "$tmp_dir/general_filtered.txt" || true
  mv "$tmp_dir/general_filtered.txt" "$general_repo"

  # AUR split: work list plus leftovers into security
  grep -xFf "$work_aur" "$explicit_aur_custom" > "$tmp_dir/work_aur_present.txt" || true
  mv "$tmp_dir/work_aur_present.txt" "$work_aur"
  grep -vxFf "$work_aur" "$explicit_aur_custom" > "$security_aur" || true

  common_sort_unique "$general_repo"
  common_sort_unique "$security_repo"
  common_sort_unique "$work_repo"
  common_sort_unique "$work_aur"
  common_sort_unique "$security_aur"

  if profile_selected general "${selected_profiles[@]}"; then
    write_manifest_file "$general_repo" "$REPO_ROOT/profiles/general/packages.pacman.txt"
    truncate_manifest_file "$REPO_ROOT/profiles/general/packages.aur.txt"
  fi

  if profile_selected work "${selected_profiles[@]}"; then
    write_manifest_file "$work_repo" "$REPO_ROOT/profiles/work/packages.pacman.txt"
    write_manifest_file "$work_aur" "$REPO_ROOT/profiles/work/packages.aur.txt"
  fi

  if profile_selected security "${selected_profiles[@]}"; then
    write_manifest_file "$security_repo" "$REPO_ROOT/profiles/security/packages.pacman.txt"
    write_manifest_file "$security_aur" "$REPO_ROOT/profiles/security/packages.aur.txt"
  fi

  if profile_selected private "${selected_profiles[@]}"; then
    log::warn "Private package manifests are not auto-generated; leaving profiles/private/packages.* unchanged"
  fi

  log::info "Package manifest snapshot computed for profile selection: ${selected_profiles[*]}"
  log::info "omarchy default package baseline: $(wc -l < "$omarchy_defaults" | tr -d ' ')"
  log::info "custom explicit repo packages: $(wc -l < "$explicit_repo_custom" | tr -d ' ')"
  log::info "custom explicit aur packages: $(wc -l < "$explicit_aur_custom" | tr -d ' ')"
  log::info "general pacman: $(wc -l < "$REPO_ROOT/profiles/general/packages.pacman.txt" | tr -d ' ')"
  log::info "work pacman: $(wc -l < "$REPO_ROOT/profiles/work/packages.pacman.txt" | tr -d ' ')"
  log::info "work aur: $(wc -l < "$REPO_ROOT/profiles/work/packages.aur.txt" | tr -d ' ')"
  log::info "security pacman: $(wc -l < "$REPO_ROOT/profiles/security/packages.pacman.txt" | tr -d ' ')"
  log::info "security aur: $(wc -l < "$REPO_ROOT/profiles/security/packages.aur.txt" | tr -d ' ')"
}

main "$@"
