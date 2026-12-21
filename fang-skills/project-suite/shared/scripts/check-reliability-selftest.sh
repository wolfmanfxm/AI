#!/bin/bash
# Cross-Run Reliability Checker Self-Test v1.0
#
# 验证 check-reliability.sh 本身（正常 / 缺失 / 异常快照 + find 优先级 + fixture manifest）：
#   1. 正常快照 → 5 个维度全部执行、Passed 5/5、exit 0（回归：((PASS++)) 在 Linux bash 不会提前退出）
#   2. 缺失快照 → exit 2，明确「未做任何比较」
#   3. 异常快照（无 confidence / 无 fixture / 无 ## 标题 / 坏 manifest）→ 仍跑完所有维度、exit 1
#   4. find 优先级 → 目录名以 .json 结尾不计数
#   5. snapshot-manifest.json → 显式 fixture 可通过（1/1）
#   6. fixture 内容变化 / 单侧缺失 → 报 mismatch / missing
#
# Usage: bash shared/scripts/check-reliability-selftest.sh
# Exit:  0 = 自测通过；1 = 有断言失败

set -uo pipefail
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
CHECKER="$SCRIPT_DIR/check-reliability.sh"

PASS=0; FAIL=0
pass() { echo "  ✅ $1"; PASS=$((PASS + 1)); }
fail() { echo "  ❌ $1"; FAIL=$((FAIL + 1)); }
assert_contains() { if printf '%s' "$2" | grep -q -- "$3"; then pass "$1"; else fail "$1 (missing: $3)"; fi; }
assert_not_contains() { if printf '%s' "$2" | grep -q -- "$3"; then fail "$1 (unexpected: $3)"; else pass "$1"; fi; }
assert_eq() { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1 (expected '$3', got '$2')"; fi; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/rel-selftest.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

# 构造一份「正常」整份 .project-knowledge 快照
make_normal_snapshot() {
  local d="$1"
  mkdir -p "$d/runtime" "$d/proposals" "$d/decisions"
  printf '{"confidence": 90, "status": "in_progress", "history": [{"task_id": "task-1", "skill": "project-analyzer", "status": "completed"}], "active_tasks": {"task-1": {"skill": "project-generator", "status": "completed"}}}\n' > "$d/runtime/state.json"
  echo '{"framework":"vue"}' > "$d/context.json"
  echo '{"nodes":[],"edges":[]}' > "$d/graph.json"
  printf '# Plan\n## Goal\nx\n## Scope\ny\n' > "$d/proposals/PLAN-task-20260101-x.md"
  printf '# Arch\n## ADR\nz\n' > "$d/decisions/ARCHITECTURE-task-20260101-x.md"
}

echo "========================================"
echo " check-reliability.sh Self-Test"
echo "========================================"
echo ""

# ── 1. 正常快照：5 维度全部执行 ────────────────────────────
echo "【1】正常快照"
make_normal_snapshot "$TMP/a"
make_normal_snapshot "$TMP/b"
OUT="$(bash "$CHECKER" "$TMP/a" "$TMP/b" 2>&1)"; RC=$?
for dim in "Structural" "Confidence" "Stage" "Fixture" "Output sections"; do
  assert_contains "维度已执行：$dim" "$OUT" "$dim"
done
assert_contains "Verdict 汇总为 5/5" "$OUT" "Passed:  5/5"
assert_contains "Stage 按真实 schema 统计 completed（history + active_tasks = 2）" "$OUT" "Stage: same completed count [(]2[)]"
assert_eq "正常快照 exit 0" "$RC" "0"

# ── 2. 缺失快照：exit 2，不做比较 ─────────────────────────
echo ""
echo "【2】缺失快照"
OUT="$(bash "$CHECKER" "$TMP/does-not-exist" "$TMP/b" 2>&1)"; RC=$?
assert_eq "缺失快照 exit 2" "$RC" "2"
assert_contains "明确说明未做比较" "$OUT" "未做任何比较"
assert_not_contains "缺失快照不进入维度检查" "$OUT" "Structural:"

# ── 3. 异常快照：坏 manifest + 无 confidence + 无 fixture + 无 ## ──
echo ""
echo "【3】异常快照（仍跑完全部维度）"
mkdir -p "$TMP/badA" "$TMP/badB"
for d in "$TMP/badA" "$TMP/badB"; do
  printf '{"tasks":{}}\n' > "$d/state.json"
  printf '# 没有二级标题\n' > "$d/note.md"
  printf 'not-json\n' > "$d/snapshot-manifest.json"
done
OUT="$(bash "$CHECKER" "$TMP/badA" "$TMP/badB" 2>&1)"; RC=$?
print_summary() { printf '%s' "$1" | grep -oE 'Passed:  [0-9]+/5'; }
assert_contains "坏 manifest 被显式报告" "$OUT" "snapshot-manifest.json 无法解析"
assert_contains "异常快照仍执行 Structural" "$OUT" "Structural:"
assert_contains "异常快照仍执行 Confidence" "$OUT" "Confidence:"
assert_contains "异常快照仍执行 Stage" "$OUT" "Stage:"
assert_contains "异常快照仍执行 Output sections" "$OUT" "Output sections:"
assert_eq "异常快照有完整汇总行" "$(print_summary "$OUT")" "Passed:  2/5"
assert_eq "异常快照 exit 1（非提前退出）" "$RC" "1"

# ── 4. find 优先级：目录名 *.json 不计数 ────────────────────
echo ""
echo "【4】find 优先级"
mkdir -p "$TMP/fa" "$TMP/fb/dir.json"
printf '{"confidence": 90}\n' > "$TMP/fa/state.json"
printf '{"confidence": 90}\n' > "$TMP/fb/state.json"
printf '# a\n' > "$TMP/fa/a.md"
printf '# a\n' > "$TMP/fb/a.md"
OUT="$(bash "$CHECKER" "$TMP/fa" "$TMP/fb" 2>&1)"
assert_contains "目录 dir.json 不计入文件数（2 → 2）" "$OUT" "Structural: 2 → 2 files"

# ── 5. snapshot-manifest.json 显式 fixture ─────────────────
echo ""
echo "【5】snapshot-manifest.json"
mkdir -p "$TMP/ma" "$TMP/mb"
for d in "$TMP/ma" "$TMP/mb"; do
  printf '{"confidence": 90}\n' > "$d/state.json"
  printf '# m\n## S\n' > "$d/note.md"
  printf '{"fixtures":["context.json"]}\n' > "$d/snapshot-manifest.json"
done
echo '{"framework":"vue"}' > "$TMP/ma/context.json"
echo '{"framework":"vue"}' > "$TMP/mb/context.json"
OUT="$(bash "$CHECKER" "$TMP/ma" "$TMP/mb" 2>&1)"
assert_contains "manifest fixture 1/1 match" "$OUT" "Fixture: 1/1 checksums match"

# ── 6. fixture 变化 / 单侧缺失 ─────────────────────────────
echo ""
echo "【6】fixture 变化与缺失"
echo '{"framework":"react"}' > "$TMP/mb/context.json"
OUT="$(bash "$CHECKER" "$TMP/ma" "$TMP/mb" 2>&1)"
assert_contains "fixture 内容变化 → mismatch 1" "$OUT" "mismatch 1"
echo '{"fixtures":["context.json","graph.json"]}' > "$TMP/ma/snapshot-manifest.json"
echo '{"fixtures":["context.json","graph.json"]}' > "$TMP/mb/snapshot-manifest.json"
echo '{"nodes":[]}' > "$TMP/ma/graph.json"
OUT="$(bash "$CHECKER" "$TMP/ma" "$TMP/mb" 2>&1)"
assert_contains "单侧缺失 fixture → missing-in-one-side 1" "$OUT" "missing-in-one-side 1"

# ── 7. Stage completion：紧凑 JSON 与带空格 JSON 等价，不一致必须检出 ──
echo ""
echo "【7】Stage completion JSON 空格无关 + 不一致不 False PASS"
mkdir -p "$TMP/ja" "$TMP/jb"
printf '{"confidence": 90, "history": [{"status": "completed"}, {"status": "completed"}]}\n' > "$TMP/ja/state.json"
printf '{"confidence":90,"history":[{"status":"completed"},{"status":"completed"}]}\n' > "$TMP/jb/state.json"
OUT="$(bash "$CHECKER" "$TMP/ja" "$TMP/jb" 2>&1)"
assert_contains "紧凑 JSON 与带空格 JSON 得到相同计数（2）" "$OUT" "Stage: same completed count [(]2[)]"

printf '{"confidence":90,"history":[{"status":"completed"}]}\n' > "$TMP/jb/state.json"
OUT="$(bash "$CHECKER" "$TMP/ja" "$TMP/jb" 2>&1)"
assert_contains "紧凑 JSON 不一致被检出（2 → 1，不是 False PASS）" "$OUT" "Stage: 2 → 1 completed [(]mismatch[)]"

printf 'not-json\n' > "$TMP/jb/state.json"
OUT="$(bash "$CHECKER" "$TMP/ja" "$TMP/jb" 2>&1)"
assert_contains "state.json 无法解析 → 明确「无法比较」" "$OUT" "state\.json 无法解析"

echo ""
echo "========================================"
echo " Summary: Pass=$PASS  Fail=$FAIL"
echo "========================================"
if [ "$FAIL" -eq 0 ]; then
  echo "✅ RELIABILITY SELFTEST PASSED"
  exit 0
else
  echo "❌ RELIABILITY SELFTEST FAILED"
  exit 1
fi
