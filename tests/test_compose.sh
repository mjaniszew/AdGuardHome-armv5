#!/usr/bin/env bash
# Brings up compose.yaml (builds arm/v5 image) on non-default ports with a temp data dir.
. "$(dirname "$0")/lib.sh"
cd "$ROOT_DIR"
export COMPOSE_PROJECT_NAME=aghtest AGH_WEB_PORT=13000 AGH_HTTP_PORT=18080 AGH_DNS_PORT=15353
# Inside the repo (gitignored /data/): Docker Desktop may not share the macOS temp dir.
mkdir -p "$ROOT_DIR/data"
AGH_DATA_DIR="$(mktemp -d "$ROOT_DIR/data/compose-test.XXXXXX")"; export AGH_DATA_DIR
trap 'docker compose down -v >/dev/null 2>&1; rm -rf "$AGH_DATA_DIR"' EXIT

assert_success docker compose config -q
cfg="$(docker compose config)"
assert_contains "$cfg" "linux/arm/v5" "compose targets arm/v5"
assert_contains "$cfg" "pull: true" "compose build always pulls base images"
docker compose up -d --build > "$PROOF_DIR/compose-up.log" 2>&1
assert_eq "$?" "0" "compose up"
if wait_http "http://127.0.0.1:13000/control/install/get_addresses" 120; then pass "wizard via compose"; else fail "wizard via compose"; fi
assert_success test -d "$AGH_DATA_DIR/work"
assert_success test -d "$AGH_DATA_DIR/conf"
ver="$(docker compose exec -T adguardhome cat /opt/adguardhome/VERSION)"
case "$ver" in v[0-9]*) pass "compose image version $ver" ;; *) fail "compose image version ($ver)" ;; esac
finish
