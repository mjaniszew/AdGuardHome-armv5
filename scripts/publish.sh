#!/usr/bin/env bash
# Build and push the arm/v5 image to a registry. Run `docker login <registry>` first.
# Usage: IMAGE=registry/user/adguardhome-armv5 scripts/publish.sh [--version vX.Y.Z|latest] [--no-latest]
#   Pushes $IMAGE:<resolved version> and (unless --no-latest) $IMAGE:latest.
# Refuse to be sourced (`. ./scripts/publish.sh`): `set -euo pipefail` and `exit` would leak into, or
# close, the caller's interactive shell. Works for bash and zsh; must run before `set`.
if { [ -n "${ZSH_EVAL_CONTEXT:-}" ] && case "$ZSH_EVAL_CONTEXT" in *:file*) true ;; *) false ;; esac; } \
  || { [ -n "${BASH_VERSION:-}" ] && [ "${BASH_SOURCE[0]}" != "$0" ]; }; then
  echo "scripts/publish.sh must be executed, not sourced. Run: ./scripts/publish.sh $*" >&2
  return 1
fi
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="${ADGUARDHOME_VERSION:-latest}"; LATEST=1
while [ $# -gt 0 ]; do
  case "$1" in
    --version) VERSION="$2"; shift 2 ;;
    --no-latest) LATEST=0; shift ;;
    -h|--help) sed -n '2,4p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done
: "${IMAGE:?IMAGE must be set, e.g. IMAGE=docker.io/<user>/adguardhome-armv5}"
VERSION="$("$ROOT_DIR/scripts/build.sh" --version "$VERSION" --print-version)"
tags=(--tag "$IMAGE:$VERSION")
if [ "$LATEST" = 1 ]; then tags+=(--tag "$IMAGE:latest"); fi
exec "$ROOT_DIR/scripts/build.sh" --version "$VERSION" "${tags[@]}" --push
