#!/usr/bin/env bash

COMMON_REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

common::repo_root() {
  printf '%s\n' "$COMMON_REPO_ROOT"
}

common::timestamp() {
  date '+%Y%m%d-%H%M%S'
}

common::require_cmd() {
  local cmd="$1"
  command -v "$cmd" >/dev/null 2>&1 || log::die "Required command not found: $cmd"
}

common::resolve_path() {
  local path="$1"
  if [[ "$path" = /* ]]; then
    printf '%s\n' "$path"
  else
    printf '%s/%s\n' "$(pwd)" "$path"
  fi
}

common::list_from_file() {
  local file="$1"
  [[ -f "$file" ]] || return 0
  awk '
    {
      gsub(/^[ \t]+|[ \t]+$/, "", $0)
      if ($0 == "" || $0 ~ /^#/) next
      print
    }
  ' "$file"
}

common::contains() {
  local needle="$1"
  shift
  local item
  for item in "$@"; do
    [[ "$item" == "$needle" ]] && return 0
  done
  return 1
}
