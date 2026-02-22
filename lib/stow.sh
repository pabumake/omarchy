#!/usr/bin/env bash

stow::package_dir() {
  local repo_root="$1"
  local pkg="$2"
  printf '%s/stow/%s\n' "$repo_root" "$pkg"
}

stow::resolve_apply_mode() {
  local mode="${STOW_APPLY_MODE:-stow}"
  case "$mode" in
    stow|restow) printf '%s\n' "$mode" ;;
    *) log::die "Invalid STOW_APPLY_MODE '$mode' (expected stow|restow)" ;;
  esac
}

stow::backup_conflicts_for_package() {
  local repo_root="$1"
  local target_home="$2"
  local backup_dir="$3"
  local pkg="$4"
  local copy_only="${STOW_BACKUP_COPY_ONLY:-0}"

  local pkg_dir
  pkg_dir="$(stow::package_dir "$repo_root" "$pkg")"
  [[ -d "$pkg_dir" ]] || log::die "Stow package not found: $pkg_dir"

  local moved=0
  local replaced_without_backup=0
  local src rel target backup_target current_target expected_target
  while IFS= read -r -d '' src; do
    [[ -f "$src" || -L "$src" ]] || continue
    rel="${src#${pkg_dir}/}"
    target="$target_home/$rel"

    if [[ -L "$target" ]]; then
      current_target="$(readlink -f "$target" || true)"
      expected_target="$(readlink -f "$src" || true)"
      if [[ "$current_target" == "$expected_target" ]]; then
        continue
      fi
    elif [[ ! -e "$target" ]]; then
      continue
    fi

    # If target already has identical content to source, replace it with symlink without backup.
    if [[ -f "$target" && -f "$src" && ! -L "$target" && ! -L "$src" ]] && cmp -s "$src" "$target"; then
      if [[ "${SETUP_DRY_RUN:-0}" == "1" ]]; then
        if [[ "$copy_only" == "1" ]]; then
          log::info "[dry-run] unchanged file, no snapshot needed: $target"
        else
          log::info "[dry-run] replace unchanged file without backup: $target"
        fi
      else
        if [[ "$copy_only" != "1" ]]; then
          rm -f "$target"
        fi
      fi
      replaced_without_backup=$((replaced_without_backup + 1))
      continue
    fi

    if [[ -e "$target" || -L "$target" ]]; then
      backup_target="$backup_dir/$rel"
      mkdir -p "$(dirname "$backup_target")"
      if [[ "${SETUP_DRY_RUN:-0}" == "1" ]]; then
        if [[ "$copy_only" == "1" ]]; then
          log::info "[dry-run] snapshot-copy $target -> $backup_target"
        else
          log::info "[dry-run] backup $target -> $backup_target"
        fi
      else
        if [[ "$copy_only" == "1" ]]; then
          cp -a "$target" "$backup_target"
        else
          mv "$target" "$backup_target"
        fi
      fi
      moved=$((moved + 1))
    fi
  done < <(find "$pkg_dir" -mindepth 1 -print0)

  if [[ "$copy_only" == "1" ]]; then
    log::info "Prepared package '$pkg' (snapshotted $moved changed conflict(s), skipped $replaced_without_backup unchanged file(s))"
  else
    log::info "Prepared package '$pkg' (backed up $moved changed conflict(s), replaced $replaced_without_backup unchanged file(s) without backup)"
  fi
}

stow::apply_package() {
  local repo_root="$1"
  local target_home="$2"
  local pkg="$3"
  local mode=''
  local stow_flag=''

  mode="$(stow::resolve_apply_mode)"
  if [[ "$mode" == "restow" ]]; then
    stow_flag='--restow'
  else
    stow_flag='--stow'
  fi

  if [[ "${SETUP_DRY_RUN:-0}" == "1" ]]; then
    if ! command -v stow >/dev/null 2>&1; then
      log::warn "[dry-run] stow is not installed; skipping stow simulation for package '$pkg'"
      return 0
    fi
    log::info "[dry-run] stow --simulate $stow_flag -d $repo_root/stow -t $target_home $pkg"
    stow --simulate "$stow_flag" -d "$repo_root/stow" -t "$target_home" "$pkg" || true
    return 0
  fi

  common::require_cmd stow
  stow "$stow_flag" -d "$repo_root/stow" -t "$target_home" "$pkg"
}

stow::load_packages_from_manifest() {
  local manifest="$1"
  common::list_from_file "$manifest"
}
