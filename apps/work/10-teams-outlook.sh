#!/usr/bin/env bash
set -euo pipefail

# Work app setup scaffold for Teams/Outlook desktop wrappers.

if [[ "${SETUP_DRY_RUN:-0}" == "1" ]]; then
  echo "[dry-run] work app setup (teams/outlook)"
  exit 0
fi

mkdir -p "$HOME/.config/teams-for-linux"
mkdir -p "$HOME/.config/outlook-for-linux"
