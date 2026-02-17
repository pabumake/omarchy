#!/usr/bin/env bash

packages::missing_from_manifest() {
  local manifest="$1"
  local pkg
  while IFS= read -r pkg; do
    pacman -Q "$pkg" >/dev/null 2>&1 || printf '%s\n' "$pkg"
  done < <(common::list_from_file "$manifest")
}

packages::install_pacman_manifest() {
  local manifest="$1"
  local missing=()
  local pkg

  [[ -f "$manifest" ]] || {
    log::warn "Pacman manifest missing: $manifest"
    return 0
  }

  while IFS= read -r pkg; do
    missing+=("$pkg")
  done < <(packages::missing_from_manifest "$manifest")

  if [[ "${#missing[@]}" -eq 0 ]]; then
    log::info "No pacman packages to install from $(basename "$manifest")"
    return 0
  fi

  log::info "Installing ${#missing[@]} pacman package(s) from $(basename "$manifest")"
  sudo::run pacman -S --needed --noconfirm "${missing[@]}"
}

packages::install_aur_manifest() {
  local manifest="$1"
  local missing=()
  local pkg

  [[ -f "$manifest" ]] || {
    log::warn "AUR manifest missing: $manifest"
    return 0
  }

  while IFS= read -r pkg; do
    pacman -Q "$pkg" >/dev/null 2>&1 || missing+=("$pkg")
  done < <(common::list_from_file "$manifest")

  if [[ "${#missing[@]}" -eq 0 ]]; then
    log::info "No AUR packages to install from $(basename "$manifest")"
    return 0
  fi

  if ! command -v yay >/dev/null 2>&1; then
    log::die "AUR packages are pending but 'yay' is not installed. Run scripts/bootstrap-prereqs.sh first."
  fi

  log::info "Installing ${#missing[@]} AUR package(s) from $(basename "$manifest")"
  if [[ "${SETUP_DRY_RUN:-0}" == "1" ]]; then
    log::info "[dry-run] yay -S --needed --noconfirm ${missing[*]}"
    return 0
  fi

  yay -S --needed --noconfirm "${missing[@]}"
}

packages::ensure_repo_block() {
  local repo_name="$1"
  local repo_block="$2"
  local pacman_conf='/etc/pacman.conf'

  if grep -Eq "^\[$repo_name\]" "$pacman_conf"; then
    log::info "Pacman repo [$repo_name] already present"
    return 0
  fi

  log::info "Adding pacman repo [$repo_name] to $pacman_conf"
  if [[ "${SETUP_DRY_RUN:-0}" == "1" ]]; then
    log::info "[dry-run] append block for [$repo_name] to $pacman_conf"
    return 0
  fi

  local tmp
  tmp="$(mktemp)"
  cat "$pacman_conf" > "$tmp"
  printf '\n%s\n' "$repo_block" >> "$tmp"
  sudo::run cp "$tmp" "$pacman_conf"
  rm -f "$tmp"

  sudo::run pacman -Sy --noconfirm
}

packages::ensure_repositories_for_profiles() {
  local profile
  local need_blackarch=0
  local need_omarchy=0

  for profile in "$@"; do
    case "$profile" in
      general) need_omarchy=1 ;;
      security) need_blackarch=1 ;;
    esac
  done

  if [[ "$need_omarchy" == "1" ]]; then
    packages::ensure_repo_block "omarchy" $'[omarchy]\nSigLevel = Optional TrustAll\nServer = https://pkgs.omarchy.org/stable/$arch'
  fi

  if [[ "$need_blackarch" == "1" ]]; then
    packages::ensure_repo_block "blackarch" $'[blackarch]\nInclude = /etc/pacman.d/blackarch-mirrorlist'
  fi
}
