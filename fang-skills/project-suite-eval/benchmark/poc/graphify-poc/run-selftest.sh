#!/usr/bin/env bash
# Graphify POC probe self-test.
#
# Proves the probe has discriminating power:
#   - suite-shaped graph: file-level impact passes, symbol-level queries are UNSUPPORTED (exit 2)
#   - graphify-shaped graph: all cases pass (exit 0)
#
# It does NOT prove Graphify works. The graphify-shaped fixture is synthetic.

set -uo pipefail
cd "$(dirname "$0")"

fail=0

echo "=== 1/2 suite-shaped baseline (expect pass=3 unsupported=7, rc=2) ==="
node probe.mjs --graph selftest/suite-graph.json --cases cases.json --label suite-baseline
rc=$?
if [ "$rc" -ne 2 ]; then
  echo "❌ expected rc=2 (symbol cases unsupported), got rc=$rc"
  fail=1
fi

echo
echo "=== 2/2 graphify-shaped self-test (expect pass=10, rc=0) ==="
node probe.mjs --graph selftest/graphify-graph.sample.json --cases cases.json --label graphify-schema-selftest
rc=$?
if [ "$rc" -ne 0 ]; then
  echo "❌ expected rc=0 (all cases pass), got rc=$rc"
  fail=1
fi

echo
if [ "$fail" -ne 0 ]; then
  echo "❌ PROBE SELF-TEST FAILED"
  exit 1
fi
echo "✅ PROBE SELF-TEST PASSED — baseline cannot answer symbol queries; schema-tolerant branch scores all cases"
