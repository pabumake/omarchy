#!/usr/bin/env bash

audit::detect_install_start() {
  local pacman_log="$1"
  awk '
    /\[ALPM\] installed / {
      if (match($0, /\[([^]]+)\]/, m)) {
        print m[1]
        exit
      }
    }
  ' "$pacman_log"
}

audit::extract_event_packages() {
  local pacman_log="$1"
  local since="$2"
  local event="$3"

  awk -v since="$since" -v event="$event" '
    {
      if (!match($0, /\[([^]]+)\]/, ts)) next
      timestamp = ts[1]
      if (since != "" && timestamp < since) next

      pattern = "\\[ALPM\\] " event " "
      if ($0 ~ pattern) {
        if (match($0, pattern "([^ ]+) \\(", p)) {
          print p[1]
        }
      }
    }
  ' "$pacman_log" | sort -u
}

audit::lines_to_json_array() {
  local src_file="$1"
  local dst_file="$2"
  jq -Rn '[inputs | select(length > 0)]' < "$src_file" > "$dst_file"
}

audit::collect_config_inventory() {
  local home_dir="$1"
  local out_lines_file="$2"

  {
    find "$home_dir" -maxdepth 1 -type f -name '.*' -printf '%P\n'
    if [[ -d "$home_dir/.config" ]]; then
      find "$home_dir/.config" -type f -printf '.config/%P\n'
    fi
  } | awk '
    !/^\.config\/(chromium|microsoft-edge|teams-for-linux|outlook-for-linux|Signal)\// &&
    !/^\.config\/Keeper Password Manager\// &&
    !/^\.ssh\// &&
    !/^\.gnupg\// &&
    !/^\.cache\// &&
    !/^\.local\/share\// &&
    !/^\.local\/state\//
  ' | sort -u > "$out_lines_file"
}

audit::write_summary_md() {
  local output_file="$1"
  local generated_at="$2"
  local since="$3"
  local install_count="$4"
  local removed_count="$5"
  local repo_count="$6"
  local aur_count="$7"
  local config_count="$8"

  cat > "$output_file" <<EOF_SUMMARY
# Omarchy Setup Audit

- Generated at: $generated_at
- Since: $since
- Installed package events (unique names): $install_count
- Removed package events (unique names): $removed_count
- Current explicit repo packages: $repo_count
- Current explicit AUR/foreign packages: $aur_count
- Config files inventoried: $config_count

## Notes

- Source of truth for package history: \`/var/log/pacman.log\`
- Upgrade-only events are not treated as additions/removals in this report.
- Inventory excludes known volatile/sensitive paths (browser profiles, session state, SSH/GPG material).
EOF_SUMMARY
}

audit::generate() {
  local output_dir="$1"
  local since_override="$2"
  local format="$3"

  common::require_cmd pacman
  common::require_cmd jq

  local pacman_log='/var/log/pacman.log'
  [[ -f "$pacman_log" ]] || log::die "Missing pacman log: $pacman_log"

  mkdir -p "$output_dir"

  local since
  if [[ -n "$since_override" ]]; then
    since="$since_override"
  else
    since="$(audit::detect_install_start "$pacman_log")"
  fi

  [[ -n "$since" ]] || log::die "Could not detect install start timestamp from $pacman_log"

  local tmp_dir
  tmp_dir="$(mktemp -d)"
  trap 'rm -rf "$tmp_dir"' RETURN

  local installed_lines="$tmp_dir/installed.txt"
  local removed_lines="$tmp_dir/removed.txt"
  local repo_lines="$tmp_dir/repo_explicit.txt"
  local aur_lines="$tmp_dir/aur_explicit.txt"
  local config_lines="$tmp_dir/config_inventory.txt"

  audit::extract_event_packages "$pacman_log" "$since" 'installed' > "$installed_lines"
  audit::extract_event_packages "$pacman_log" "$since" 'removed' > "$removed_lines"
  pacman -Qqen | sort -u > "$repo_lines"
  pacman -Qqem | sort -u > "$aur_lines"
  audit::collect_config_inventory "$HOME" "$config_lines"

  local installed_json="$tmp_dir/installed.json"
  local removed_json="$tmp_dir/removed.json"
  local repo_json="$tmp_dir/repo.json"
  local aur_json="$tmp_dir/aur.json"
  local config_json="$tmp_dir/config.json"

  audit::lines_to_json_array "$installed_lines" "$installed_json"
  audit::lines_to_json_array "$removed_lines" "$removed_json"
  audit::lines_to_json_array "$repo_lines" "$repo_json"
  audit::lines_to_json_array "$aur_lines" "$aur_json"
  audit::lines_to_json_array "$config_lines" "$config_json"

  local now
  now="$(date -Iseconds)"

  if [[ "$format" == "json" || "$format" == "both" ]]; then
    jq -n \
      --arg generated_at "$now" \
      --arg since "$since" \
      --slurpfile packages "$installed_json" \
      '{generated_at: $generated_at, since: $since, count: ($packages[0] | length), packages: $packages[0]}' \
      > "$output_dir/packages-installed-since-install.json"

    jq -n \
      --arg generated_at "$now" \
      --arg since "$since" \
      --slurpfile packages "$removed_json" \
      '{generated_at: $generated_at, since: $since, count: ($packages[0] | length), packages: $packages[0]}' \
      > "$output_dir/packages-removed-since-install.json"

    jq -n \
      --arg generated_at "$now" \
      --slurpfile repo "$repo_json" \
      --slurpfile aur "$aur_json" \
      '{generated_at: $generated_at, repo_explicit: $repo[0], aur_explicit: $aur[0], repo_count: ($repo[0]|length), aur_count: ($aur[0]|length)}' \
      > "$output_dir/explicit-current.json"

    jq -n \
      --arg generated_at "$now" \
      --slurpfile files "$config_json" \
      '{generated_at: $generated_at, file_count: ($files[0] | length), files: $files[0]}' \
      > "$output_dir/config-inventory.json"
  fi

  if [[ "$format" == "md" || "$format" == "both" ]]; then
    audit::write_summary_md \
      "$output_dir/summary.md" \
      "$now" \
      "$since" \
      "$(wc -l < "$installed_lines" | tr -d ' ')" \
      "$(wc -l < "$removed_lines" | tr -d ' ')" \
      "$(wc -l < "$repo_lines" | tr -d ' ')" \
      "$(wc -l < "$aur_lines" | tr -d ' ')" \
      "$(wc -l < "$config_lines" | tr -d ' ')"
  fi

  log::info "Audit generated in: $output_dir"
}
