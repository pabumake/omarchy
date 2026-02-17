#!/usr/bin/env bash
set -euo pipefail

# Baseline post-install app setup for general profile.
# Keep actions idempotent and safe for repeated runs.

if [[ "${SETUP_DRY_RUN:-0}" == "1" ]]; then
  echo "[dry-run] general desktop baseline setup"
  exit 0
fi

mkdir -p "$HOME/.local/bin"
