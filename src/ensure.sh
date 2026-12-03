#!/usr/bin/env bash

ensure::env_variable_exist() {
  if [[ -z "${!1:-}" ]]; then
    log::error "The env variable $1 is required."
    exit 1
  fi
}

ensure::command_exist() {
  if ! command -v "$1" >/dev/null 2>&1; then
    log::error "The command $1 is required. Install it on the runner."
    exit 1
  fi
}
