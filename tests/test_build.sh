#!/usr/bin/env bash
# Builds the image via scripts/build.sh and plain docker build; checks platform and version handling.
. "$(dirname "$0")/lib.sh"

echo "-- latest resolves"
LATEST="$("$ROOT_DIR/scripts/build.sh" --print-version)"
case "$LATEST" in v[0-9]*.[0-9]*.[0-9]*) pass "default (latest) -> $LATEST" ;; *) fail "latest resolution ($LATEST)" ;; esac
assert_eq "$("$ROOT_DIR/scripts/build.sh" --version latest --print-version)" "$LATEST" "--version latest same as default"

echo "-- build default (latest) version"
mkdir -p "$ROOT_DIR/dist"
DIST_TEST="$(mktemp -d "$ROOT_DIR/dist/test.XXXXXX")"
DIST_DIR="$DIST_TEST" "$ROOT_DIR/scripts/build.sh" --tag "$TEST_IMAGE" > "$PROOF_DIR/build.log" 2>&1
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

echo "-- dist export round trip"
TAR="adguardhome-armv5-$LATEST.tar"
assert_success test -s "$DIST_TEST/$TAR"
(cd "$DIST_TEST" && shasum -a 256 -c "$TAR.sha256") > "$PROOF_DIR/dist-export.log" 2>&1 && pass "checksum verifies" || fail "checksum verifies"
ls -l "$DIST_TEST" >> "$PROOF_DIR/dist-export.log"
assert_contains "$(tar -tf "$DIST_TEST/$TAR")" "manifest.json" "tarball is a docker save archive"
docker rmi "$TEST_IMAGE" >/dev/null
docker load -i "$DIST_TEST/$TAR" >> "$PROOF_DIR/dist-export.log" 2>&1
assert_eq "$?" "0" "docker load from dist tarball"
arch="$(docker image inspect "$TEST_IMAGE" --format '{{.Os}}/{{.Architecture}}/{{.Variant}}')"
assert_eq "$arch" "linux/arm/v5" "loaded image is linux/arm/v5"
ver="$(docker run --rm --platform "$PLATFORM" "$TEST_IMAGE" --version 2>&1)"
assert_contains "$ver" "$LATEST" "loaded image runs AdGuard Home $LATEST"
rm -rf "$DIST_TEST"

echo "-- build pinned older version"
"$ROOT_DIR/scripts/build.sh" --version v0.107.80 --tag adguardhome-armv5:test-old --no-dist >> "$PROOF_DIR/build.log" 2>&1
assert_eq "$?" "0" "build.sh --version v0.107.80"
ver="$(docker run --rm --platform "$PLATFORM" adguardhome-armv5:test-old --version 2>&1)"
assert_contains "$ver" "v0.107.80" "pinned version installed"
docker rmi adguardhome-armv5:test-old >/dev/null 2>&1

echo "-- nonexistent version fails"
"$ROOT_DIR/scripts/build.sh" --version v9.9.9 --tag adguardhome-armv5:test-bad --no-dist >/dev/null 2>&1
if [ "$?" -ne 0 ]; then pass "unknown version fails build"; else fail "unknown version built"; fi

echo "-- plain docker build (no script) defaults to latest"
docker buildx build --platform "$PLATFORM" --load -t adguardhome-armv5:test-plain "$ROOT_DIR" >> "$PROOF_DIR/build.log" 2>&1
assert_eq "$?" "0" "plain docker build"
file_ver="$(docker run --rm --platform "$PLATFORM" --entrypoint cat adguardhome-armv5:test-plain /opt/adguardhome/VERSION)"
assert_eq "$file_ver" "$LATEST" "Dockerfile resolves latest itself"
docker rmi adguardhome-armv5:test-plain >/dev/null 2>&1

finish
