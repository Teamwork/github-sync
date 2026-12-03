#!/usr/bin/env bash
set -euo pipefail

PROJECT_HOME="$(cd "$(dirname "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd)"

export PROJECT_HOME

# shellcheck disable=SC1090
source "$PROJECT_HOME/src/main.sh"

main

exit $?
