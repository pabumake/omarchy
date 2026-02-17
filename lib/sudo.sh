#!/usr/bin/env bash

sudo::is_dry_run() {
  [[ "${SETUP_DRY_RUN:-0}" == "1" ]]
}

sudo::run() {
  if sudo::is_dry_run; then
    log::info "[dry-run] sudo $*"
    return 0
  fi
  sudo "$@"
}

sudo::ensure_session() {
  sudo::is_dry_run && return 0
  if [[ "${EUID}" -eq 0 ]]; then
    return 0
  fi
  sudo -v
}
