#!/usr/bin/env bash
set -euo pipefail

# Work browser bootstrap placeholder.

if [[ "${SETUP_DRY_RUN:-0}" == "1" ]]; then
  echo "[dry-run] work browser workflow setup"
  exit 0
fi

mkdir -p "$HOME/.local/share/applications"
