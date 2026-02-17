#!/usr/bin/env bash

profiles::all() {
  printf '%s\n' general work security private
}

profiles::is_valid() {
  local profile="$1"
  case "$profile" in
    general|work|security|private|all) return 0 ;;
    *) return 1 ;;
  esac
}

profiles::expand_csv() {
  local token=''
  local profile=''
  local part=''
  local -a parts=()
  local -a expanded=()
  local -A seen=()

  for token in "$@"; do
    IFS=',' read -r -a parts <<< "$token"
    for part in "${parts[@]}"; do
      profile="$(printf '%s' "$part" | tr -d '[:space:]')"
      [[ -n "$profile" ]] || continue

      if ! profiles::is_valid "$profile"; then
        return 1
      fi

      if [[ "$profile" == "all" ]]; then
        while IFS= read -r profile; do
          [[ -n "$profile" ]] || continue
          if [[ -z "${seen[$profile]:-}" ]]; then
            expanded+=("$profile")
            seen[$profile]=1
          fi
        done < <(profiles::all)
        continue
      fi

      if [[ -z "${seen[$profile]:-}" ]]; then
        expanded+=("$profile")
        seen[$profile]=1
      fi
    done
  done

  printf '%s\n' "${expanded[@]}"
}
