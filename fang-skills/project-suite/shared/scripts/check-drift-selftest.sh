#!/bin/bash
# check-drift.sh Self-Test v1.0
#
# 验证 Drift 6/7（Adapter Capability Seam）本身的双向判别力：
#   1. 合法 fixture（有 consumer 的 operation + 无 consumer 的 optional + 无 consumer 的 formal）
#      → 引用解析通过；optional 判 Optional/POC；formal 判「声明未消费」；exit 0
#   2. operation 级错误引用（domain 存在但 operation 不存在）→ 必须报 Unregistered 且 exit 1
#      （旧版只查 domain，这一例会被放过 —— 负向证据）
#   3. registry 不可解析 → 必须响亮失败，不得在空清单上静默 ✅
#
# Usage: bash shared/scripts/check-drift-selftest.sh
# Exit:  0 = 自测通过；1 = 有断言失败

set -uo pipefail
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
CHECKER="$SCRIPT_DIR/check-drift.sh"

PASS=0; FAIL=0
pass() { echo "  ✅ $1"; PASS=$((PASS + 1)); }
fail() { echo "  ❌ $1"; FAIL=$((FAIL + 1)); }
assert_contains() { if printf '%s' "$2" | grep -qE -- "$3"; then pass "$1"; else fail "$1 (missing: $3)"; fi; }
assert_not_contains() { if printf '%s' "$2" | grep -qE -- "$3"; then fail "$1 (unexpected: $3)"; else pass "$1"; fi; }
assert_eq() { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1 (expected '$3', got '$2')"; fi; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/drift-selftest.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

make_skill() {   # $1=skills dir, $2=SKILL.md 内容
  mkdir -p "$1/aa-skill"
  cat > "$1/aa-skill/skill.yaml" <<'YAML'
id: aa-skill
version: "1.0.0"
produces: [Code]
stages: [discovery, execution, delivery]
interface:
  inputs:
    - { name: in, type: planning, required: true, source: user }
  outputs:
    - { name: out, type: implementation, confidence_range: "80-90" }
YAML
  printf '%s\n' "$2" > "$1/aa-skill/SKILL.md"
}

cat > "$TMP/registry.yaml" <<'YAML'
adapters:
  alpha:
    description: fixture
    providers:
      primary: bash
    operations:
      used: { tool: Bash, description: consumed }
      orphan: { tool: Bash, description: formal but unconsumed }
      opt: { tool: Bash, optional: true, description: optional }
YAML

echo "========================================"
echo " check-drift.sh Self-Test (Drift 6/7)"
echo "========================================"
echo ""

# ── 1. 合法 fixture：三个分支各归其类 ─────────────────────
echo "【1】合法 fixture"
make_skill "$TMP/skills-ok" '# AA Skill
使用 `@adapter:alpha.used` 读取内容。'
OUT="$(DRIFT_SKILLS_DIR="$TMP/skills-ok" DRIFT_ADAPTER_REGISTRY="$TMP/registry.yaml" bash "$CHECKER" 2>&1)"; RC=$?
assert_eq "合法 fixture exit 0" "$RC" "0"
assert_contains "引用解析通过" "$OUT" "All @adapter: references resolve"
assert_contains "optional 标 Optional/POC" "$OUT" "Optional/POC.*alpha\(opt\)"
assert_contains "无 consumer 的 formal 被点名" "$OUT" "声明未消费.*alpha\(orphan\)"
assert_not_contains "有 consumer 的 used 不被误报" "$OUT" "声明未消费.*used"
assert_contains "Seam 计数正确" "$OUT" "正式已消费 1 · Optional/POC 1 · 声明未消费 1"
assert_contains "有警告但无 drift 时措辞为 NO BLOCKING DRIFT" "$OUT" "NO BLOCKING DRIFT"

# ── 2. 负向：domain 存在但 operation 不存在 ───────────────
echo ""
echo "【2】operation 级错误引用（旧版只查 domain 会放过）"
make_skill "$TMP/skills-bad" '# AA Skill
使用 `@adapter:alpha.nope`。'
OUT="$(DRIFT_SKILLS_DIR="$TMP/skills-bad" DRIFT_ADAPTER_REGISTRY="$TMP/registry.yaml" bash "$CHECKER" 2>&1)"; RC=$?
assert_eq "错误 operation 引用 exit 1" "$RC" "1"
assert_contains "报 operation 级未注册" "$OUT" "Unregistered adapter reference: @adapter:alpha\.nope"

# ── 3. 负向：registry 不可解析必须响亮失败 ────────────────
echo ""
echo "【3】registry 缺失/不可解析"
OUT="$(DRIFT_SKILLS_DIR="$TMP/skills-ok" DRIFT_ADAPTER_REGISTRY="$TMP/no-such-registry.yaml" bash "$CHECKER" 2>&1)"; RC=$?
assert_eq "registry 不可解析 exit 1" "$RC" "1"
assert_contains "明确拒绝给出结论" "$OUT" "无法从 .* 解析 operations"

echo ""
echo "========================================"
echo " Passed: $PASS  Failed: $FAIL"
echo "========================================"
if [ "$FAIL" -gt 0 ]; then
  echo "❌ check-drift selftest FAILED"
  exit 1
fi
echo "✅ check-drift selftest PASSED"
exit 0
