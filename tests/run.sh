#!/usr/bin/env bash
# Runs the action against a mock Teamwork API
# (tests/mock-teamwork.py) for every case in tests/cases, and compares the exit
# code, stderr and requests the mock received with the case's expected file.
#
# A case is a directory with:
#   event.json  the GitHub event payload
#   inputs      KEY=VALUE lines: GITHUB_EVENT_NAME, the INPUT_* env vars GitHub
#               creates for the action's inputs, and any other env such as
#               IGNORE_PROJECT_IDS. Inputs that aren't set are empty.
#   expected    what the run should produce
#
# Usage: tests/run.sh [--update] [filter]
#   --update  rewrites the expected files from the current output
#   filter    only runs the cases whose name contains it
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)

update=false
filter=
for arg in "$@"; do
  if [ "$arg" == "--update" ]; then
    update=true
  else
    filter=$arg
  fi
done

mock_pid=
work=$(mktemp -d)
trap '[ -n "$mock_pid" ] && kill "$mock_pid" 2>/dev/null; rm -rf "$work"' EXIT

# Runs the action for the case in $1 the way GitHub does: inputs as INPUT_* env
# vars, with nothing else from this shell's environment but PATH and HOME.
run_case() {
  local -r dir=$1

  local env_vars=(PATH="$PATH" HOME="$HOME" GITHUB_REPOSITORY=acme/webapp GITHUB_EVENT_PATH="$dir/event.json"
    INPUT_TEAMWORK_URI=http://localhost:8080 INPUT_TEAMWORK_API_TOKEN=test-token)
  local line
  while IFS= read -r line || [ -n "$line" ]; do
    case $line in ''|'#'*) continue ;; esac
    env_vars+=("$line")
  done < "$dir/inputs"

  env -i "${env_vars[@]}" bash "$ROOT/entrypoint.sh"
}

python3 "$ROOT/tests/mock-teamwork.py" "$work/requests" > "$work/mock.log" 2>&1 &
mock_pid=$!
for _ in $(seq 50); do
  if grep -q listening "$work/mock.log"; then
    break
  fi
  sleep 0.1
done
if ! grep -q listening "$work/mock.log"; then
  echo "The mock Teamwork API didn't start:" >&2
  cat "$work/mock.log" >&2
  exit 1
fi

ran=0
failed=0
for dir in "$ROOT"/tests/cases/*/; do
  dir=${dir%/}
  name=$(basename "$dir")
  case $name in *"$filter"*) ;; *) continue ;; esac
  ran=$((ran + 1))

  : > "$work/requests"
  code=0
  run_case "$dir" > "$work/stdout" 2> "$work/stderr" || code=$?
  {
    echo "exit code: $code"
    if [ -s "$work/stderr" ]; then
      echo
      echo "stderr:"
      sed 's/^/  /' "$work/stderr"
    fi
    cat "$work/requests"
  } > "$work/actual"

  if $update; then
    cp "$work/actual" "$dir/expected"
    echo "updated  $name"
  elif diff -u "$dir/expected" "$work/actual" > "$work/diff" 2>&1; then
    echo "ok       $name"
  else
    failed=$((failed + 1))
    echo "FAIL     $name"
    sed 's/^/    /' "$work/diff"
    echo "    action stdout:"
    sed 's/^/      /' "$work/stdout"
  fi
done

echo
if ((ran == 0)); then
  echo "No cases match '$filter'"
  exit 1
fi
if $update; then
  echo "Updated $ran expected file(s), review them before committing"
elif ((failed > 0)); then
  echo "$failed of $ran case(s) failed"
  exit 1
else
  echo "All $ran case(s) passed"
fi
