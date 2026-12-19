#!/usr/bin/env bash
# Host-only checks for scripts/*.sh (stub docker, no real builds).
. "$(dirname "$0")/lib.sh"
STUB="$(mktemp -d)"
cat > "$STUB/docker" <<'STUBEOF'
#!/bin/sh
# Stub docker: prints its args; `save -o FILE` creates a dummy FILE.
echo "stub docker $*"
if [ "$1" = save ]; then
  while [ $# -gt 0 ]; do [ "$1" = -o ] && echo dummy-image > "$2"; shift; done
fi
STUBEOF
chmod +x "$STUB/docker"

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
out="$(cd "$ROOT_DIR" && PATH="$STUB:$PATH" ./scripts/build.sh --version v1.0.2 --tag x:y --no-dist 2>&1)"
assert_contains "$out" "stub docker buildx build --pull" "executed build.sh runs docker"
out="$(cd "$ROOT_DIR" && IMAGE=x PATH="$STUB:$PATH" ./scripts/publish.sh --version v1.0.2 2>&1)"
assert_contains "$out" "--tag x:v1.0.2 --tag x:latest --push" "executed publish.sh pushes"

echo "-- dist export"
# Fake version so a real dist/ tarball is never overwritten.
V=v0.0.0-test
out="$(cd "$ROOT_DIR" && PATH="$STUB:$PATH" ./scripts/build.sh --version $V 2>&1)"
assert_contains "$out" "stub docker save --platform linux/arm/v5 -o $ROOT_DIR/dist/adguardhome-armv5-$V.tar adguardhome-armv5:$V adguardhome-armv5:latest" "default build saves all tags to ./dist"
assert_success test -f "$ROOT_DIR/dist/adguardhome-armv5-$V.tar.sha256"
(cd "$ROOT_DIR/dist" && shasum -a 256 -c "adguardhome-armv5-$V.tar.sha256" >/dev/null 2>&1) && pass "checksum file verifies" || fail "checksum file verifies"
assert_contains "$(cat "$ROOT_DIR/dist/adguardhome-armv5-$V.tar.sha256")" "  adguardhome-armv5-$V.tar" "checksum file uses bare file name"
rm -f "$ROOT_DIR/dist/adguardhome-armv5-$V.tar" "$ROOT_DIR/dist/adguardhome-armv5-$V.tar.sha256"

D="$(mktemp -d)"
out="$(cd "$ROOT_DIR" && DIST_DIR="$D" IMAGE=me/agh PATH="$STUB:$PATH" ./scripts/build.sh --version $V 2>&1)"
assert_contains "$out" "-o $D/agh-$V.tar me/agh:$V me/agh:latest" "DIST_DIR and IMAGE basename respected"
out="$(cd "$ROOT_DIR" && DIST_DIR="$D" PATH="$STUB:$PATH" ./scripts/build.sh --version $V --tag x:y 2>&1)"
assert_contains "$out" "-o $D/adguardhome-armv5-$V.tar x:y" "custom tags saved"
out="$(cd "$ROOT_DIR" && DIST_DIR="$D" PATH="$STUB:$PATH" ./scripts/build.sh --version $V --no-dist 2>&1)"
assert_not_contains "$out" "stub docker save" "--no-dist skips export"
assert_contains "$out" "stub docker buildx build" "--no-dist still builds"
out="$(cd "$ROOT_DIR" && DIST_DIR="$D" PATH="$STUB:$PATH" ./scripts/build.sh --version $V --push 2>&1)"
assert_not_contains "$out" "stub docker save" "--push skips export"
rm -rf "$D"

rm -rf "$STUB"
finish
