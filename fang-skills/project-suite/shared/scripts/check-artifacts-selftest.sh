#!/bin/bash
# check-artifacts.sh Self-Test v1.0
#
# 验证 §5 ID Traceability 的**结构化定义识别**（定义只认 PLAN 模板中的固定位置）：
#   1. 负向 D：Context 正文提到 D-001 / 不在 `# Decision` 表首列 → 不算定义；ADR implements D-001 必须报孤立
#   2. 负向 AC：普通正文提到 AC-001 / 不在 `# Acceptance Criteria` 表首列 → 不算定义；REVIEW against AC-001 必须报孤立
#   3. 正向：R/D/T/AC 均按模板结构化定义（含 markdown 粗体 satisfies）→ 全部解析，无孤立 ID
#   4. 负向 R：正文提到的 R-001 不算 Scope In 定义 → satisfies: R-001 必须报孤立
#
# Usage: bash shared/scripts/check-artifacts-selftest.sh
# Exit:  0 = 自测通过；1 = 有断言失败

set -uo pipefail
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
CHECKER="$SCRIPT_DIR/check-artifacts.sh"

PASS=0; FAIL=0
pass() { echo "  ✅ $1"; PASS=$((PASS + 1)); }
fail() { echo "  ❌ $1"; FAIL=$((FAIL + 1)); }
assert_contains() { if printf '%s' "$2" | grep -q -- "$3"; then pass "$1"; else fail "$1 (missing: $3)"; fi; }
assert_not_contains() { if printf '%s' "$2" | grep -q -- "$3"; then fail "$1 (unexpected: $3)"; else pass "$1"; fi; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/artifacts-selftest.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

run_case() {   # $1=case dir → 打印 report
  local kd="$1/.project-knowledge"
  bash "$CHECKER" "$kd" >/dev/null 2>&1 || true
  cat "$kd/artifact-consistency-report.md"
}

echo "========================================"
echo " check-artifacts.sh Self-Test (§5 ID)"
echo "========================================"
echo ""

# ── 1. 负向 D：Context 提到 D-001 不算定义 ───────────────
echo "【1】D：Context 提到 D-001 不算 Decision 定义"
KD="$TMP/d-case/.project-knowledge"
mkdir -p "$KD/proposals" "$KD/decisions"
cat > "$KD/proposals/PLAN-task-d.md" <<'EOF'
# PLAN: demo

# Scope

**In:**
- R-001: do something

# Context

> 这里只是正文提到 D-001，不是 Decision 定义。

# Decision

| ID | 决策内容 | 上下文 | 候选方案 | 影响 Tasks |
|----|---------|--------|---------|-----------|
| D-002 | real decision | ctx | A / B | T-001 |

# Task Breakdown

#### T-001: do it
- **satisfies:** R-001
EOF
cat > "$KD/decisions/ARCHITECTURE-task-d.md" <<'EOF'
# Architecture
implements: D-001
EOF
OUT="$(run_case "$TMP/d-case")"
assert_contains "未定义的 D-001 被检出" "$OUT" "ADR 的 implements 引用 D-001"
assert_not_contains "表首列 D-002 不被误报" "$OUT" "implements 引用 D-002"

# ── 2. 负向 AC：正文提到 AC-001 不算 AC 定义 ────────────
echo ""
echo "【2】AC：正文提到 AC-001 不算 Acceptance Criteria 定义"
KD="$TMP/ac-case/.project-knowledge"
mkdir -p "$KD/proposals" "$KD/reports"
cat > "$KD/proposals/PLAN-task-ac.md" <<'EOF'
# PLAN: demo

# Scope

**In:**
- R-001: do something

# Context

> 正文提到 AC-001，但不在 `# Acceptance Criteria` 表格首列。

# Task Breakdown

#### T-001: do it
- **satisfies:** R-001
EOF
cat > "$KD/reports/REVIEW-task-ac.md" <<'EOF'
# Review
- **against**: AC-001
EOF
OUT="$(run_case "$TMP/ac-case")"
assert_contains "未定义的 AC-001 被检出" "$OUT" "Review Finding 的 against 引用 AC-001"

# ── 3. 正向：结构化定义全部解析 ──────────────────────────
echo ""
echo "【3】正向：R/D/T/AC 按模板定义 → 无孤立引用"
KD="$TMP/ok/.project-knowledge"
mkdir -p "$KD/proposals" "$KD/decisions" "$KD/reports"
cat > "$KD/proposals/PLAN-task-ok.md" <<'EOF'
# PLAN: demo

# Scope

**In:**
- R-001: upload avatar

**Out:**
- other things

# Context

> 正文提到 R-999 / D-999 / AC-999，不应被当作定义。

# Decision

| ID | 决策内容 | 上下文 | 候选方案 | 影响 Tasks |
|----|---------|--------|---------|-----------|
| D-001 | store or stream? | ctx | A / B | T-001 |

# Task Breakdown

#### T-001: upload
- **satisfies:** R-001
- **依赖:** D-001

# Acceptance Criteria

| ID | 可证伪条件 | 验证方式 | 验证角色 | 追溯 |
|----|-----------|---------|---------|------|
| AC-001 | avatar saved | test | Reviewer | verifies: T-001 |
EOF
cat > "$KD/decisions/ARCHITECTURE-task-ok.md" <<'EOF'
# Architecture
implements: D-001
EOF
cat > "$KD/reports/REVIEW-task-ok.md" <<'EOF'
# Review
- **against**: AC-001
EOF
OUT="$(run_case "$TMP/ok")"
assert_contains "Task task-ok 全部 ID 解析" "$OUT" "\[Task task-ok\] ID 引用全部解析"
assert_not_contains "正文里的 R-999 不触发孤立引用" "$OUT" "R-999"
assert_not_contains "正文里的 D-999 不触发孤立引用" "$OUT" "D-999"
assert_not_contains "正文里的 AC-999 不触发孤立引用" "$OUT" "AC-999"

# ── 4. 负向 R：正文 R-001 不算 Scope In 定义 ─────────────
echo ""
echo "【4】R：正文提到 R-001 不算 Scope In 定义"
KD="$TMP/r-case/.project-knowledge"
mkdir -p "$KD/proposals"
cat > "$KD/proposals/PLAN-task-r.md" <<'EOF'
# PLAN: demo

# Context

> 正文提到 R-001，但 Scope 没有定义它。

# Task Breakdown

#### T-001: do it
- **satisfies:** R-001
EOF
OUT="$(run_case "$TMP/r-case")"
assert_contains "未定义的 R-001 被检出" "$OUT" "satisfies 引用 R-001"

echo ""
echo "========================================"
echo " Passed: $PASS  Failed: $FAIL"
echo "========================================"
if [ "$FAIL" -gt 0 ]; then
  echo "❌ check-artifacts selftest FAILED"
  exit 1
fi
echo "✅ check-artifacts selftest PASSED"
exit 0
