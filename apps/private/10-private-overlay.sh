#!/usr/bin/env bash
set -euo pipefail

# Private profile overlay hook. Keep secrets outside this repo.

if [[ "${SETUP_DRY_RUN:-0}" == "1" ]]; then
  echo "[dry-run] private overlay setup"
  exit 0
fi

mkdir -p "$HOME/.config/omarchy-private"
