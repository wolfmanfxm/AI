#!/usr/bin/env bash
# Graphify provider adapter self-test.
#
# Proves:
#   - callers/references work on resolved edges
#   - calls/indirect_call are never returned as references; empty/unknown relations are ignored
#   - file impact works through file -> contains -> callers
#   - Vue alias/component imports are explicitly partial (or unsupported),
#     never silently resolved or guessed
#
# Usage: bash shared/scripts/check-graphify-provider.sh

set -uo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
ADAPTER="$DIR/graphify-provider.mjs"
GRAPH="$DIR/graphify-provider.selftest.json"
REAL_GRAPH="$DIR/graphify-provider.graphify-0.9.130.json"

FAIL=0
PASS=0

assert_json () {
  local label="$1" expr="$2" json="$3"
  if printf '%s' "$json" | node -e '
    let s = ""
    process.stdin.on("data", d => s += d)
    process.stdin.on("end", () => {
      let j
      try { j = JSON.parse(s) } catch (e) { console.error("invalid JSON: " + e.message); process.exit(1) }
      const expr = process.argv[1]
      let ok = false
      try { ok = Function("j", `return (${expr})`)(j) } catch (e) { console.error("bad assertion: " + e.message); process.exit(1) }
      if (!ok) { console.error("assertion failed: " + expr); process.exit(1) }
    })
  ' "$expr"; then
    echo "  ✅ $label"
    PASS=$((PASS + 1))
  else
    echo "  ❌ $label"
    FAIL=$((FAIL + 1))
  fi
}

echo "========================================"
echo " Graphify Provider Adapter Self-Test"
echo "========================================"

OUT=$(node "$ADAPTER" capabilities --graph "$GRAPH")
assert_json "capabilities: callers supported, file_impact partial, alias refs detected" \
  'j.supported === true && j.capabilities.supported.callers === true && j.capabilities.partial.file_impact === true && j.graph_info.has_alias_refs === true' "$OUT"
assert_json "capabilities: no unimplemented symbol_search/symbol_definition advertised" \
  'j.capabilities.supported.symbol_search === undefined && j.capabilities.supported.symbol_definition === undefined' "$OUT"

OUT=$(node "$ADAPTER" callers --graph "$GRAPH" --symbol formatPrice)
assert_json "callers formatPrice -> OrderTable" \
  'j.supported === true && j.results.some(r => r.owner === "OrderTable" && r.relation === "calls")' "$OUT"

OUT=$(node "$ADAPTER" references --graph "$GRAPH" --symbol formatPrice)
assert_json "references formatPrice -> OrderTable (via references edge)" \
  'j.supported === true && j.results.some(r => r.owner === "OrderTable" && r.relation === "references")' "$OUT"
assert_json "references formatPrice: calls edges are NOT returned as references" \
  'j.results.every(r => r.relation !== "calls" && r.relation !== "indirect_call") && !j.results.some(r => r.label === "priceText()")' "$OUT"
assert_json "references formatPrice: empty/unknown relations are excluded" \
  '!j.results.some(r => /^mystery/.test(r.label)) && j.results.every(r => r.relation !== "")' "$OUT"

OUT=$(node "$ADAPTER" callers --graph "$GRAPH" --symbol formatPrice)
assert_json "callers formatPrice: empty/unknown relations are excluded" \
  '!j.results.some(r => /^mystery/.test(r.label))' "$OUT"

OUT=$(node "$ADAPTER" impact --graph "$GRAPH" --target src/utils/format.js)
assert_json "file impact format.js -> OrderTable, partial due to alias refs" \
  'j.supported === true && j.partial === true && j.results.some(r => r.owner === "OrderTable") && j.limitations.some(l => l.code === "vue-alias-or-component-import-unresolved")' "$OUT"
assert_json "file impact format.js: empty/unknown relations are excluded" \
  '!j.results.some(r => /^mystery/.test(r.label))' "$OUT"

OUT=$(node "$ADAPTER" impact --graph "$GRAPH" --target src/api/order.js)
assert_json "file impact order.js -> OrderList via contains -> calls" \
  'j.supported === true && j.partial === true && j.results.some(r => r.owner === "OrderList")' "$OUT"

OUT=$(node "$ADAPTER" impact --graph "$GRAPH" --target src/repositories/OrderRepository.java)
assert_json "Java file impact OrderRepository.java -> OrderService, not partial" \
  'j.supported === true && j.partial === false && j.results.some(r => r.owner === "OrderService")' "$OUT"

OUT=$(node "$ADAPTER" impact --graph "$GRAPH" --target src/alias-only.vue)
RC=$?
assert_json "alias-only Vue file is explicitly unsupported (not silently empty)" \
  'j.supported === false && j.reason === "vue-alias-or-component-import-unresolved"' "$OUT"
if [ "$RC" -ne 3 ]; then
  echo "  ❌ alias-only expected exit 3, got $RC"
  FAIL=$((FAIL + 1))
else
  echo "  ✅ alias-only exit 3"
  PASS=$((PASS + 1))
fi

# ── Real Graphify 0.9.130 output fixture (sanitized) ───────────────────────
if [ -f "$REAL_GRAPH" ]; then
  OUT=$(node "$ADAPTER" references --graph "$REAL_GRAPH" --symbol save)
  assert_json "real Graphify output: references save returns references, not calls" \
    'j.supported === true && j.results.some(r => r.relation === "references") && j.results.every(r => r.relation !== "calls" && r.relation !== "indirect_call") && !j.results.some(r => r.label === ".submit()")' "$OUT"

  OUT=$(node "$ADAPTER" callers --graph "$REAL_GRAPH" --symbol save)
  assert_json "real Graphify output: callers save still returns calling method" \
    'j.supported === true && j.results.some(r => r.owner === "OrderService" && r.relation === "calls")' "$OUT"

  OUT=$(node "$ADAPTER" capabilities --graph "$REAL_GRAPH")
  assert_json "real Graphify output: alias refs detected, file_impact partial" \
    'j.supported === true && j.graph_info.has_alias_refs === true && j.capabilities.partial.file_impact === true' "$OUT"
else
  echo "  ❌ real Graphify fixture missing: $REAL_GRAPH"
  FAIL=$((FAIL + 1))
fi

echo "========================================"
echo " Pass=$PASS  Fail=$FAIL"
if [ "$FAIL" -ne 0 ]; then
  echo "❌ GRAPHIFY PROVIDER SELF-TEST FAILED"
  exit 1
fi
echo "✅ GRAPHIFY PROVIDER SELF-TEST PASSED — resolved edges work; Vue alias is explicitly partial/unsupported"
exit 0
