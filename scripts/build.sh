#!/usr/bin/env bash
# Build the AdGuard Home linux/arm/v5 image.
# Usage: scripts/build.sh [--version vX.Y.Z|latest] [--tag name:tag]... [--push] [--no-dist] [--print-version]
#   Env: IMAGE (default adguardhome-armv5), ADGUARDHOME_VERSION (default latest), DIST_DIR (default ./dist)
#   Without --tag, tags $IMAGE:<version> and $IMAGE:latest. Without --push, loads into local Docker and
#   exports DIST_DIR/<basename IMAGE>-<version>.tar (+ .sha256) for manual upload; --no-dist skips that.
# Refuse to be sourced (`. ./scripts/build.sh`): `set -euo pipefail` and `exit` would leak into, or
# close, the caller's interactive shell. Works for bash and zsh; must run before `set`.
if { [ -n "${ZSH_EVAL_CONTEXT:-}" ] && case "$ZSH_EVAL_CONTEXT" in *:file*) true ;; *) false ;; esac; } \
  || { [ -n "${BASH_VERSION:-}" ] && [ "${BASH_SOURCE[0]}" != "$0" ]; }; then
  echo "scripts/build.sh must be executed, not sourced. Run: ./scripts/build.sh $*" >&2
  return 1
fi
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
IMAGE="${IMAGE:-adguardhome-armv5}"
VERSION="${ADGUARDHOME_VERSION:-latest}"
PLATFORM="linux/arm/v5"
DIST_DIR="${DIST_DIR:-$ROOT_DIR/dist}"
TAGS=(); OUTPUT="--load"; PRINT_ONLY=0; DIST=1

usage() { sed -n '2,6p' "$0" | sed 's/^# \{0,1\}//'; }
while [ $# -gt 0 ]; do
  case "$1" in
    --version) VERSION="$2"; shift 2 ;;
    --tag) TAGS+=("$2"); shift 2 ;;
    --push) OUTPUT="--push"; shift ;;
    --no-dist) DIST=0; shift ;;
    --print-version) PRINT_ONLY=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "unknown argument: $1" >&2; usage >&2; exit 2 ;;
  esac
done

if [ "$VERSION" = "latest" ]; then
  VERSION="$(curl -fsSL https://static.adtidy.org/adguardhome/release/version.json \
    | sed -n 's/.*"version": *"\(v[^"]*\)".*/\1/p' | head -n1)"
  [ -n "$VERSION" ] || { echo "could not resolve latest AdGuard Home version" >&2; exit 1; }
fi
if [ "$PRINT_ONLY" = 1 ]; then echo "$VERSION"; exit 0; fi
[ ${#TAGS[@]} -gt 0 ] || TAGS=("$IMAGE:$VERSION" "$IMAGE:latest")

args=(); for t in "${TAGS[@]}"; do args+=(--tag "$t"); done
echo "Building AdGuard Home $VERSION for $PLATFORM -> ${TAGS[*]}"
# --pull: resolve base images from the registry per stage platform. With the classic image store a
# local tag holds a single platform (e.g. an arm/v5 debian:trixie-slim after `docker run --platform
# linux/arm/v5 debian:trixie-slim`), which would otherwise be reused for the native fetch stage.
docker buildx build --pull --platform "$PLATFORM" \
  --build-arg "ADGUARDHOME_VERSION=$VERSION" \
  "${args[@]}" "$OUTPUT" "$ROOT_DIR"

# Export the loaded image as a `docker save` tarball (e.g. for MikroTik /container import).
if [ "$OUTPUT" = "--load" ] && [ "$DIST" = 1 ]; then
  mkdir -p "$DIST_DIR"
  tar_name="${IMAGE##*/}-$VERSION.tar"
  docker save --platform "$PLATFORM" -o "$DIST_DIR/$tar_name" "${TAGS[@]}"
  if command -v sha256sum >/dev/null 2>&1; then sum=(sha256sum); else sum=(shasum -a 256); fi
  (cd "$DIST_DIR" && "${sum[@]}" "$tar_name" > "$tar_name.sha256")
  echo "Exported $DIST_DIR/$tar_name"
fi
