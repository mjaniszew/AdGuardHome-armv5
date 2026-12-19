#!/usr/bin/env bash
# Host-only checks for scripts/*.sh (stub docker, no real builds).
. "$(dirname "$0")/lib.sh"
STUB="$(mktemp -d)"
printf '#!/bin/sh\necho "stub docker $*"\n' > "$STUB/docker"; chmod +x "$STUB/docker"

echo "-- sourcing is refused without touching the caller's shell"
# `. ./scripts/build.sh` would run `set -euo pipefail` in the interactive shell and break prompt
# hooks (e.g. VS Code: "RPROMPT: parameter not set") or close the terminal on `exit`.
for script in build.sh publish.sh; do
  for sh in bash zsh; do
    command -v "$sh" >/dev/null || { echo "  SKIP $sh not installed"; continue; }
    out="$(cd "$ROOT_DIR" && IMAGE=x PATH="$STUB:$PATH" "$sh" -c '
      . ./scripts/'"$script"' --version v1.0.2 --tag x:y
      echo "rc=$?"
      [[ -o nounset ]] && echo NOUNSET_ON
      [[ -o errexit ]] && echo ERREXIT_ON
      echo "shell still alive"' 2>&1)"
    assert_contains "$out" "rc=1" "$sh: sourcing $script returns 1"
    assert_contains "$out" "./scripts/$script" "$sh: message tells how to run $script"
    assert_not_contains "$out" "stub docker" "$sh: sourcing $script does not build"
    assert_not_contains "$out" "NOUNSET_ON" "$sh: nounset not leaked by $script"
    assert_not_contains "$out" "ERREXIT_ON" "$sh: errexit not leaked by $script"
    assert_contains "$out" "shell still alive" "$sh: caller shell survives $script"
  done
done

echo "-- executing still works"
out="$(cd "$ROOT_DIR" && PATH="$STUB:$PATH" ./scripts/build.sh --version v1.0.2 --tag x:y 2>&1)"
assert_contains "$out" "stub docker buildx build --pull" "executed build.sh runs docker"
out="$(cd "$ROOT_DIR" && IMAGE=x PATH="$STUB:$PATH" ./scripts/publish.sh --version v1.0.2 2>&1)"
assert_contains "$out" "--tag x:v1.0.2 --tag x:latest --push" "executed publish.sh pushes"

rm -rf "$STUB"
finish
