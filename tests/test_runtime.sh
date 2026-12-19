#!/usr/bin/env bash
# Runs the image under QEMU: install wizard, setup via API, authenticated status, DNS resolution.
. "$(dirname "$0")/lib.sh"
C=agh-test-runtime
run_bg "$C" -p 127.0.0.1::3000/tcp -p 127.0.0.1::53/udp "$TEST_IMAGE"
P="$(host_port "$C" 3000/tcp)"
BASE="http://127.0.0.1:$P"

echo "-- install wizard"
if wait_http "$BASE/control/install/get_addresses" 120; then pass "wizard up"; else fail "wizard not reachable"; fi
curl -fsS "$BASE/control/install/get_addresses" | jq . > "$PROOF_DIR/api-get_addresses.json"
assert_success jq -e '.web_port' "$PROOF_DIR/api-get_addresses.json"
code="$(curl -s -o /dev/null -w '%{http_code}' "$BASE/install.html")"
assert_eq "$code" "200" "install.html served"

echo "-- complete setup via API"
body='{"web":{"ip":"0.0.0.0","port":3000},"dns":{"ip":"0.0.0.0","port":53},"username":"admin","password":"testpassword123"}'
code="$(curl -s -o "$PROOF_DIR/api-configure.txt" -w '%{http_code}' -H 'Content-Type: application/json' -d "$body" "$BASE/control/install/configure")"
assert_eq "$code" "200" "configure returns 200"
sleep 5
assert_success docker exec "$C" test -f /opt/adguardhome/conf/AdGuardHome.yaml
if wait_http "$BASE/login.html" 60; then pass "web UI up after setup"; else fail "web UI down after setup"; fi
curl -s -u admin:testpassword123 "$BASE/control/status" | jq . > "$PROOF_DIR/api-status.json"
assert_success jq -e '.running == true' "$PROOF_DIR/api-status.json"

echo "-- DNS answers"
out="$(docker exec "$C" nslookup example.org 127.0.0.1 2>&1)"
printf '%s\n' "$out" > "$PROOF_DIR/dns-nslookup.txt"
assert_contains "$out" $'Name:\texample.org' "DNS resolves via AdGuard Home"

docker logs "$C" > "$PROOF_DIR/runtime-container.log" 2>&1
finish
