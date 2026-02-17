#!/usr/bin/env bash

log::_ts() {
  date '+%Y-%m-%d %H:%M:%S'
}

log::info() {
  printf '[%s] [INFO] %s\n' "$(log::_ts)" "$*"
}

log::warn() {
  printf '[%s] [WARN] %s\n' "$(log::_ts)" "$*" >&2
}

log::error() {
  printf '[%s] [ERROR] %s\n' "$(log::_ts)" "$*" >&2
}

log::die() {
  log::error "$*"
  exit 1
}
