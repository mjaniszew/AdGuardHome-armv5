#!/usr/bin/env bash
# Unit tests for docker/entrypoint.sh (runs on the host, no Docker needed).
. "$(dirname "$0")/lib.sh"
EP="$ROOT_DIR/docker/entrypoint.sh"
TMP="$(mktemp -d)"
ep() { env -i PATH="$PATH" AGH_DRY_RUN=1 AGH_BIN=/bin/agh AGH_WORK_DIR="$TMP/w" AGH_CONF_DIR="$TMP/c" "$@"; }

echo "-- defaults"
out="$(ep sh "$EP" 2>&1)"
assert_eq "$out" "/bin/agh --no-check-update -c $TMP/c/AdGuardHome.yaml -w $TMP/w" "default command"
assert_success test -d "$TMP/w"
assert_success test -d "$TMP/c"
perm="$(stat -f %Lp "$TMP/w" 2>/dev/null || stat -c %a "$TMP/w")"
assert_eq "$perm" "700" "new work dir created with 0700 (AdGuard Home permcheck)"
perm="$(stat -f %Lp "$TMP/c" 2>/dev/null || stat -c %a "$TMP/c")"
assert_eq "$perm" "700" "new conf dir created with 0700"

echo "-- log level"
out="$(ep AGH_LOG_LEVEL=debug sh "$EP" 2>&1)"
assert_contains "$out" " -v" "debug adds -v"
out="$(ep AGH_LOG_LEVEL=DEBUG sh "$EP" 2>&1)"
assert_contains "$out" " -v" "level is case-insensitive"
out="$(ep AGH_LOG_LEVEL=info sh "$EP" 2>&1)"
assert_not_contains "$out" " -v" "info has no -v"
out="$(ep AGH_LOG_LEVEL=trace sh "$EP" 2>&1)"; rc=$?
assert_eq "$rc" "1" "invalid level exits 1"
assert_contains "$out" "AGH_LOG_LEVEL" "invalid level error message"

echo "-- update check"
out="$(ep AGH_NO_CHECK_UPDATE=false sh "$EP" 2>&1)"
assert_not_contains "$out" "--no-check-update" "update check can be enabled"

echo "-- extra args"
out="$(ep sh "$EP" --web-addr 0.0.0.0:8080 2>&1)"
assert_contains "$out" "-w $TMP/w --web-addr 0.0.0.0:8080" "extra args appended"

echo "-- custom dirs"
out="$(ep AGH_WORK_DIR="$TMP/x/work" AGH_CONF_DIR="$TMP/x/conf" sh "$EP" 2>&1)"
assert_contains "$out" "-c $TMP/x/conf/AdGuardHome.yaml -w $TMP/x/work" "custom dirs"
assert_success test -d "$TMP/x/work"

rm -rf "$TMP"
finish
