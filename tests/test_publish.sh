#!/usr/bin/env bash
# Publishes to a throwaway local registry (never a real remote) and checks tags + platform.
. "$(dirname "$0")/lib.sh"
R=agh-test-registry
REG=localhost:5555
docker rm -f "$R" >/dev/null 2>&1
docker run -d --name "$R" -p 127.0.0.1:5555:5000 registry:2 >/dev/null
CONTAINERS="$CONTAINERS $R"
if wait_http "http://127.0.0.1:5555/v2/" 30; then pass "local registry up"; else fail "local registry up"; fi

echo "-- publish pinned version + latest"
IMAGE="$REG/adguardhome-armv5" "$ROOT_DIR/scripts/publish.sh" --version v1.0.2 > "$PROOF_DIR/publish.log" 2>&1
assert_eq "$?" "0" "publish.sh to local registry (log: docs/proof/publish.log)"
tags="$(curl -fsS http://127.0.0.1:5555/v2/adguardhome-armv5/tags/list)"
echo "$tags" > "$PROOF_DIR/registry-tags.json"
assert_contains "$tags" "v1.0.2" "version tag pushed"
assert_contains "$tags" "latest" "latest tag pushed"
plat="$(docker buildx imagetools inspect "$REG/adguardhome-armv5:v1.0.2" --format '{{json .Image}}' | jq -r '"\(.os)/\(.architecture)/\(.variant)"')"
printf '%s\n' "$plat" > "$PROOF_DIR/registry-image-platform.txt"
assert_eq "$plat" "linux/arm/v5" "pushed image is linux/arm/v5"

echo "-- --no-latest"
IMAGE="$REG/agh-nolatest" "$ROOT_DIR/scripts/publish.sh" --version v1.0.2 --no-latest >> "$PROOF_DIR/publish.log" 2>&1
tags="$(curl -fsS http://127.0.0.1:5555/v2/agh-nolatest/tags/list | jq -c .tags)"
assert_contains "$tags" "v1.0.2" "version tag pushed"
assert_not_contains "$tags" "latest" "latest not pushed with --no-latest"

echo "-- IMAGE required"
out="$(env -u IMAGE "$ROOT_DIR/scripts/publish.sh" 2>&1)"; rc=$?
if [ "$rc" -ne 0 ]; then pass "publish without IMAGE fails"; else fail "publish without IMAGE succeeded"; fi
assert_contains "$out" "IMAGE" "explains IMAGE is required"
finish
