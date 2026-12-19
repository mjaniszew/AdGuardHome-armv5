#!/usr/bin/env bash
# Verifies runtime env vars inside a real container: work/conf dirs and log level.
. "$(dirname "$0")/lib.sh"

# wait_log CONTAINER PATTERN [timeout_s] -> 0 once PATTERN appears in container logs
wait_log() {
  local i=0
  while [ "$i" -lt "${3:-90}" ]; do
    docker logs "$1" 2>&1 | grep -q "$2" && return 0
    sleep 1; i=$((i + 1))
  done
  return 1
}

echo "-- custom dirs"
C=agh-test-env
run_bg "$C" -p 127.0.0.1::3000/tcp -e AGH_WORK_DIR=/data/work -e AGH_CONF_DIR=/data/conf "$TEST_IMAGE"
P="$(host_port "$C" 3000/tcp)"
if wait_http "http://127.0.0.1:$P/control/install/get_addresses" 120; then pass "wizard up"; else fail "wizard up"; fi
assert_success docker exec "$C" test -d /data/work
assert_success docker exec "$C" test -d /data/conf
args="$(docker exec "$C" cat /proc/1/cmdline | tr '\0' ' ')"
printf '%s\n' "$args" > "$PROOF_DIR/env-custom-dirs-cmdline.txt"
assert_contains "$args" "-c /data/conf/AdGuardHome.yaml -w /data/work" "AdGuard Home started with custom dirs"
assert_contains "$args" "--no-check-update" "update check disabled"

echo "-- debug log level"
D=agh-test-debug
run_bg "$D" -e AGH_LOG_LEVEL=debug "$TEST_IMAGE"
wait_log "$D" "starting plain server" 120
logs="$(docker logs "$D" 2>&1)"; printf '%s\n' "$logs" > "$PROOF_DIR/log-debug.txt"
assert_contains "$logs" "[debug]" "debug lines present"

echo "-- info log level"
I=agh-test-info
run_bg "$I" -e AGH_LOG_LEVEL=info "$TEST_IMAGE"
wait_log "$I" "starting plain server" 120
logs="$(docker logs "$I" 2>&1)"; printf '%s\n' "$logs" > "$PROOF_DIR/log-info.txt"
assert_contains "$logs" "[info]" "info lines present"
assert_not_contains "$logs" "[debug]" "no debug lines at info"
assert_not_contains "$logs" "found unexpected permissions" "no permcheck warnings with default dirs"

echo "-- invalid log level"
out="$(docker run --rm --platform "$PLATFORM" -e AGH_LOG_LEVEL=trace "$TEST_IMAGE" 2>&1)"; rc=$?
assert_eq "$rc" "1" "invalid level -> exit 1"
assert_contains "$out" "invalid AGH_LOG_LEVEL" "error message"

finish
