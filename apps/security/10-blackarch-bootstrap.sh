#!/usr/bin/env bash
set -euo pipefail

# Security profile sanity checks for BlackArch setup.

if [[ "${SETUP_DRY_RUN:-0}" == "1" ]]; then
  echo "[dry-run] security setup bootstrap"
  exit 0
fi

if [[ ! -f /etc/pacman.d/blackarch-mirrorlist ]]; then
  echo "[warn] /etc/pacman.d/blackarch-mirrorlist not found"
fi
