#!/usr/bin/env bash
# Runs all test files in order; build test first so later tests reuse the image.
# Usage: tests/run.sh [test_file.sh ...]
set -u
cd "$(dirname "$0")"
order="test_entrypoint.sh test_scripts.sh test_build.sh test_runtime.sh test_env.sh test_compose.sh test_publish.sh"
failed=""
for t in ${*:-$order}; do
  echo "== $t"
  bash "./$t" || failed="$failed $t"
done
if [ -n "$failed" ]; then echo "FAILED:$failed"; exit 1; fi
echo "ALL TESTS PASSED"
