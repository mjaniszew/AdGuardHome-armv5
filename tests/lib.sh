#!/usr/bin/env bash
# Shared test helpers. Bash 3.2 compatible (macOS default).
set -u
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TEST_IMAGE="${TEST_IMAGE:-adguardhome-armv5:test}"
PLATFORM="linux/arm/v5"
PROOF_DIR="$ROOT_DIR/docs/proof"
mkdir -p "$PROOF_DIR"
FAILS=0
CONTAINERS=""

pass() { printf '  PASS %s\n' "$1"; }
fail() { printf '  FAIL %s\n' "$1"; FAILS=$((FAILS + 1)); }
assert_eq() { if [ "$1" = "$2" ]; then pass "$3"; else fail "$3 (expected '$2', got '$1')"; fi; }
assert_contains() { case "$1" in *"$2"*) pass "$3" ;; *) fail "$3 (missing '$2' in: $(printf '%s' "$1" | head -c 400))" ;; esac; }
assert_not_contains() { case "$1" in *"$2"*) fail "$3 (unexpected '$2')" ;; *) pass "$3" ;; esac; }
assert_success() { if "$@" >/dev/null 2>&1; then pass "$*"; else fail "$*"; fi; }

# run_bg NAME [docker run args...] -> starts detached container, registers for cleanup
run_bg() {
  local name="$1"; shift
  docker rm -f "$name" >/dev/null 2>&1 || true
  docker run -d --name "$name" --platform "$PLATFORM" "$@" >/dev/null
  CONTAINERS="$CONTAINERS $name"
}
cleanup() { for c in $CONTAINERS; do docker rm -f "$c" >/dev/null 2>&1 || true; done; }
trap cleanup EXIT

# host_port CONTAINER CONTAINER_PORT/PROTO -> published host port
host_port() { docker port "$1" "$2" | head -n1 | sed 's/.*://'; }

# wait_http URL [timeout_s] -> 0 when URL returns HTTP 2xx (QEMU start can take ~30s)
wait_http() {
  local url="$1" t="${2:-90}" i=0
  while [ "$i" -lt "$t" ]; do
    curl -fsS -o /dev/null "$url" 2>/dev/null && return 0
    sleep 1; i=$((i + 1))
  done
  return 1
}

finish() { if [ "$FAILS" -eq 0 ]; then echo "OK"; exit 0; else echo "$FAILS failure(s)"; exit 1; fi; }
