#!/usr/bin/env bash
# Builds the image via scripts/build.sh and plain docker build; checks platform and version handling.
. "$(dirname "$0")/lib.sh"

echo "-- latest resolves"
LATEST="$("$ROOT_DIR/scripts/build.sh" --print-version)"
case "$LATEST" in v[0-9]*.[0-9]*.[0-9]*) pass "default (latest) -> $LATEST" ;; *) fail "latest resolution ($LATEST)" ;; esac
assert_eq "$("$ROOT_DIR/scripts/build.sh" --version latest --print-version)" "$LATEST" "--version latest same as default"

echo "-- build.sh always pulls base images (stub docker records args)"
# Classic image store keeps one platform per tag; without --pull a foreign-arch local base image
# (e.g. arm/v5 debian:trixie-slim) would be reused for the native fetch stage.
STUB="$(mktemp -d)"
printf '#!/bin/sh\necho "$*" >> "$STUB_LOG"\n' > "$STUB/docker"; chmod +x "$STUB/docker"
STUB_LOG="$STUB/log" PATH="$STUB:$PATH" "$ROOT_DIR/scripts/build.sh" --version v1.0.2 --tag x:y >/dev/null
assert_contains "$(cat "$STUB/log")" "buildx build --pull --platform linux/arm/v5" "build.sh passes --pull"
rm -rf "$STUB"

echo "-- build default (latest) version"
"$ROOT_DIR/scripts/build.sh" --tag "$TEST_IMAGE" > "$PROOF_DIR/build.log" 2>&1
assert_eq "$?" "0" "build.sh succeeds (log: docs/proof/build.log)"
arch="$(docker image inspect "$TEST_IMAGE" --format '{{.Os}}/{{.Architecture}}/{{.Variant}}')"
assert_eq "$arch" "linux/arm/v5" "image platform is linux/arm/v5"
ver="$(docker run --rm --platform "$PLATFORM" "$TEST_IMAGE" --version 2>&1)"
assert_contains "$ver" "$LATEST" "default installs latest AdGuard Home"
env_ver="$(docker image inspect "$TEST_IMAGE" --format '{{range .Config.Env}}{{println .}}{{end}}')"
assert_contains "$env_ver" "ADGUARDHOME_VERSION=$LATEST" "concrete version recorded in image env"
file_ver="$(docker run --rm --platform "$PLATFORM" --entrypoint cat "$TEST_IMAGE" /opt/adguardhome/VERSION)"
assert_eq "$file_ver" "$LATEST" "VERSION file in image"
size="$(docker image inspect "$TEST_IMAGE" --format '{{.Size}}')"
if [ "$size" -lt 80000000 ]; then pass "image < 80MB ($size)"; else fail "image too big ($size)"; fi

echo "-- build pinned older version"
"$ROOT_DIR/scripts/build.sh" --version v0.107.80 --tag adguardhome-armv5:test-old >> "$PROOF_DIR/build.log" 2>&1
assert_eq "$?" "0" "build.sh --version v0.107.80"
ver="$(docker run --rm --platform "$PLATFORM" adguardhome-armv5:test-old --version 2>&1)"
assert_contains "$ver" "v0.107.80" "pinned version installed"
docker rmi adguardhome-armv5:test-old >/dev/null 2>&1

echo "-- nonexistent version fails"
"$ROOT_DIR/scripts/build.sh" --version v9.9.9 --tag adguardhome-armv5:test-bad >/dev/null 2>&1
if [ "$?" -ne 0 ]; then pass "unknown version fails build"; else fail "unknown version built"; fi

echo "-- plain docker build (no script) defaults to latest"
docker buildx build --platform "$PLATFORM" --load -t adguardhome-armv5:test-plain "$ROOT_DIR" >> "$PROOF_DIR/build.log" 2>&1
assert_eq "$?" "0" "plain docker build"
file_ver="$(docker run --rm --platform "$PLATFORM" --entrypoint cat adguardhome-armv5:test-plain /opt/adguardhome/VERSION)"
assert_eq "$file_ver" "$LATEST" "Dockerfile resolves latest itself"
docker rmi adguardhome-armv5:test-plain >/dev/null 2>&1

finish
