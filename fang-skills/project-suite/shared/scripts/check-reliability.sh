#!/bin/bash
# Cross-Run Reliability Checker v1.1
# Compares two .project-knowledge snapshots to measure skill stability.
#
# Usage: bash shared/scripts/check-reliability.sh <snapshot-A> <snapshot-B>
#   snapshot-A/B: 两次运行的 .project-knowledge 快照目录。推荐整份复制：
#     cp -r .project-knowledge/ snapshots/run-$(date +%Y%m%d-%H%M%S)/
#   至少包含 runtime 数据（state.json 位于快照根或 runtime/state.json）。
#
#   Fixture 输入（对比两次运行是否用同一份输入）：
#     - 可选 <snapshot>/snapshot-manifest.json 显式声明（路径相对快照根）：
#       { "schemaVersion": "1.0", "task_id": "task-...",
#         "fixtures": ["context.json", "graph.json",
#                      "proposals/PLAN-task-xxx.md",
#                      "decisions/ARCHITECTURE-task-xxx.md"] }
#     - 未提供 manifest 时自动发现 context.json / graph.json /
#       PLAN-*.md / ARCHITECTURE-*.md（按相对路径配对）。
#
# Exit: 0 = RELIABILITY HIGH; 1 = ADEQUATE/LOW warnings; 2 = FAILED（快照不可读）

set -euo pipefail

SNAPSHOT_A="${1:-}"
SNAPSHOT_B="${2:-}"

if [ -z "$SNAPSHOT_A" ] || [ -z "$SNAPSHOT_B" ]; then
  echo "Usage: bash check-reliability.sh <snapshot-A-dir> <snapshot-B-dir>"
  echo ""
  echo "Snapshots are copies of .project-knowledge/ from two different runs (at least runtime data)."
  echo "Create a snapshot: cp -r .project-knowledge/ snapshots/run-$(date +%Y%m%d-%H%M%S)/"
  echo "Optional fixture manifest: <snapshot>/snapshot-manifest.json"
  exit 1
fi

red() { echo -e "\033[31m$1\033[0m"; }
yellow() { echo -e "\033[33m$1\033[0m"; }
green() { echo -e "\033[32m$1\033[0m"; }

# state.json 兼容两种快照布局：整份 .project-knowledge 快照（runtime/state.json）
# 或只复制 runtime/ 的快照（state.json 在快照根）。
STATE_A="$SNAPSHOT_A/state.json"
[ -f "$STATE_A" ] || STATE_A="$SNAPSHOT_A/runtime/state.json"
STATE_B="$SNAPSHOT_B/state.json"
[ -f "$STATE_B" ] || STATE_B="$SNAPSHOT_B/runtime/state.json"
PASS=0; WARN=0; FAIL=0

echo "========================================"
echo " Cross-Run Reliability Report"
echo " Run A: $SNAPSHOT_A"
echo " Run B: $SNAPSHOT_B"
echo "========================================"
echo ""

# ⚠️ 快照可读性前置检查。没有这一步、`set -euo pipefail` 下快照不存在时脚本会
#    **在打完表头后静默中止**（exit 1）——与「查出问题」用同一个退出码，调用方无法区分
#    「比较完成但不可靠」和「根本没比较」。
#    同时这也让 FAIL 有了真实含义。
# ⚠️ 计数器一律用 `X=$((X + 1))`，不要用 `((X++))`：后者的退出状态是递增**前**的值，
#    从 0 递增时返回 1，GNU bash 4+ 的 `set -e` 会让脚本当场退出（macOS bash 3.2 不触发，
#    所以只在 Linux/CI 上炸——更难发现）。
for d in "$SNAPSHOT_A" "$SNAPSHOT_B"; do
  if [ ! -d "$d" ]; then
    red "  ❌ 快照目录不存在或不可读：$d"
    FAIL=$((FAIL + 1))
  fi
done
if [ "$FAIL" -gt 0 ]; then
  echo ""
  red "❌ RELIABILITY CHECK FAILED — 快照不可读，**未做任何比较**（不是「稳定」）"
  exit 2
fi

# ═══ Dimension 1: Structural — output file count ═══
# ⚠️ find 的 AND 比 OR 绑定更紧：不写括号时 `*.json` 不受 `-type f` 约束（目录名以 .json 结尾也会计数）。
count_a=$(find "$SNAPSHOT_A" -type f \( -name "*.md" -o -name "*.json" \) 2>/dev/null | wc -l | tr -d ' ')
count_b=$(find "$SNAPSHOT_B" -type f \( -name "*.md" -o -name "*.json" \) 2>/dev/null | wc -l | tr -d ' ')
if [ "$count_a" -gt 0 ] && [ "$count_b" -gt 0 ]; then
  delta=$((count_b - count_a))
  pct=$(( delta * 100 / (count_a > 0 ? count_a : 1) ))
  abs_pct=${pct#-}
  if [ "$abs_pct" -le 20 ]; then
    green "  ✅ Structural: ${count_a} → ${count_b} files (Δ${pct}% ≤ 20%)"
    PASS=$((PASS + 1))
  else
    yellow "  ⚠️  Structural: ${count_a} → ${count_b} files (Δ${pct}% > 20%)"
    WARN=$((WARN + 1))
  fi
else
  yellow "  ⚠️  Structural: insufficient data (A:$count_a B:$count_b)"
  WARN=$((WARN + 1))
fi

# ═══ Dimension 2: Confidence stability ═══
# ⚠️ 关键：**「比不了」必须与「比了且稳定」区分开**。
#    取不到 confidence 时两边都是**空串**，`$((conf_a - conf_b))` 把空变量当 0 → Δ0 → ✅「稳定」。
if [ -f "$STATE_A" ] && [ -f "$STATE_B" ]; then
  # 空白容忍：文档样例是 `"confidence": 92`（带空格），但 JSON.stringify 产出的是 `"confidence":92`
  # （无空格）。正则必须容忍 `[[:space:]]*`。
  conf_a=$(grep -oE '"confidence"[[:space:]]*:[[:space:]]*[0-9]+' "$STATE_A" 2>/dev/null | grep -oE '[0-9]+' | head -1 || true)
  conf_b=$(grep -oE '"confidence"[[:space:]]*:[[:space:]]*[0-9]+' "$STATE_B" 2>/dev/null | grep -oE '[0-9]+' | head -1 || true)
  if [ -z "$conf_a" ] || [ -z "$conf_b" ]; then
    yellow "  ⚠️  Confidence: 至少一侧没有可读的 confidence 数值（A:'${conf_a}' B:'${conf_b}'）——**无法比较**，不等于稳定"
    WARN=$((WARN + 1))
  else
    delta=$((conf_a - conf_b))
    abs_delta=${delta#-}
    if [ "$abs_delta" -le 15 ]; then
      green "  ✅ Confidence: ${conf_a} → ${conf_b} (Δ${delta} ≤ 15)"
      PASS=$((PASS + 1))
    else
      yellow "  ⚠️  Confidence: ${conf_a} → ${conf_b} (Δ${delta} > 15)"
      WARN=$((WARN + 1))
    fi
  fi
else
  yellow "  ⚠️  Confidence: state.json missing in one snapshot"
  WARN=$((WARN + 1))
fi

# ═══ Dimension 3: Stage completion ═══
# ⚠️ 必须用 JSON 解析而不是 `grep -c '"status": "completed"'`：
#    合法 JSON 写成紧凑格式 `"status":"completed"` 时 grep 恒为 0，两个快照都数出 0 →
#    `0 == 0` → False PASS（把真实不一致误判为稳定）。
#    计数口径按 state.json 的真实 schema（见 runtime/state/state.md）：
#      history[].status === "completed" + active_tasks.*.status === "completed"（根 status 是项目态，不计）。
#    解析失败/缺 node → "无法比较"（WARN），绝不当作 0 参与相等比较。
count_completed() {   # $1=state.json → 数字 | PARSE_ERROR | NO_NODE
  if ! command -v node >/dev/null 2>&1; then echo "NO_NODE"; return 0; fi
  node -e '
    const fs = require("fs");
    let j;
    try { j = JSON.parse(fs.readFileSync(process.argv[1], "utf8")); }
    catch (e) { console.log("PARSE_ERROR"); process.exit(0); }
    let n = 0;
    if (Array.isArray(j.history)) n += j.history.filter(h => h && h.status === "completed").length;
    if (j.active_tasks && typeof j.active_tasks === "object" && !Array.isArray(j.active_tasks)) {
      n += Object.values(j.active_tasks).filter(t => t && t.status === "completed").length;
    }
    console.log(n);
  ' "$1" 2>/dev/null || echo "PARSE_ERROR"
}

if [ -f "$STATE_A" ] && [ -f "$STATE_B" ]; then
  completed_a=$(count_completed "$STATE_A")
  completed_b=$(count_completed "$STATE_B")
  case "$completed_a$completed_b" in
    *PARSE_ERROR*|*NO_NODE*)
      yellow "  ⚠️  Stage: state.json 无法解析或缺少 node（A:'${completed_a}' B:'${completed_b}'）——**无法比较**，不等于稳定"
      WARN=$((WARN + 1))
      ;;
    *)
      if [ "$completed_a" -eq "$completed_b" ]; then
        green "  ✅ Stage: same completed count ($completed_a)"
        PASS=$((PASS + 1))
      else
        yellow "  ⚠️  Stage: ${completed_a} → ${completed_b} completed (mismatch)"
        WARN=$((WARN + 1))
      fi
      ;;
  esac
else
  yellow "  ⚠️  Stage: state.json missing"
  WARN=$((WARN + 1))
fi

# ═══ Dimension 4: Fixture checksums (compare fixture file content stability) ═══
# ⚠️ 陷阱：
#   1. 摘要不能用 `md5 -q ... || echo ""`：平台没有 md5 时两侧都是空串 → 误判相等。
#      先探 md5 是否可用；比对失败时两侧用**不同**哨兵值。
#   2. Fixture 输入由 snapshot-manifest.json 声明，或自动发现
#      context.json / graph.json / PLAN-*.md / ARCHITECTURE-*.md（仅当快照包含 .project-knowledge
#      根产物时才存在；只复制 runtime/ 时须用 manifest 或整份快照）。
if ! command -v md5 >/dev/null 2>&1 && ! command -v md5sum >/dev/null 2>&1; then
  yellow "  ⚠️  Fixture: 平台既无 md5 也无 md5sum —— **无法校验**，不等于稳定"
  WARN=$((WARN + 1))
else
  md5_of() {   # $1=文件；输出摘要，失败输出唯一哨兵
    if command -v md5 >/dev/null 2>&1; then md5 -q "$1" 2>/dev/null || echo "FAILED:$1"
    else md5sum "$1" 2>/dev/null | cut -d' ' -f1 || echo "FAILED:$1"; fi
  }
  fixture_list() {   # $1=快照目录 → 每行一个相对快照根的 fixture 路径
    local dir="$1"
    if [ -f "$dir/snapshot-manifest.json" ]; then
      if command -v node >/dev/null 2>&1; then
        node -e '
          const fs = require("fs");
          try {
            const m = JSON.parse(fs.readFileSync(process.argv[1], "utf8"));
            for (const f of (m.fixtures || [])) {
              const s = String(f).replace(/^\.\//, "");
              if (s) console.log(s);
            }
          } catch (e) { process.exit(2); }
        ' "$dir/snapshot-manifest.json" 2>/dev/null || echo "__MANIFEST_ERROR__"
      else
        echo "__MANIFEST_ERROR__"
      fi
      return 0
    fi
    ( cd "$dir" && find . -type f \( -name "context.json" -o -name "graph.json" -o -name "PLAN-*.md" -o -name "ARCHITECTURE-*.md" \) 2>/dev/null | sed 's|^\./||' | LC_ALL=C sort ) || true
  }

  LIST_A="$(fixture_list "$SNAPSHOT_A")"
  LIST_B="$(fixture_list "$SNAPSHOT_B")"
  if printf '%s\n%s\n' "$LIST_A" "$LIST_B" | grep -q "^__MANIFEST_ERROR__$"; then
    yellow "  ⚠️  Fixture: snapshot-manifest.json 无法解析（或缺少 node）—— **无法校验**"
    WARN=$((WARN + 1))
  else
    UNION_FIXTURES="$(printf '%s\n%s\n' "$LIST_A" "$LIST_B" | grep -v '^$' | LC_ALL=C sort -u || true)"
    fixture_total=0; fixture_matches=0; fixture_mismatch=0; fixture_missing=0
    while IFS= read -r rel; do
      [ -n "$rel" ] || continue
      fa="$SNAPSHOT_A/$rel"; fb="$SNAPSHOT_B/$rel"
      fixture_total=$((fixture_total + 1))
      if [ -f "$fa" ] && [ -f "$fb" ]; then
        sa=$(md5_of "$fa"); sb=$(md5_of "$fb")
        if [ "$sa" = "$sb" ] && [ "${sa#FAILED:}" = "$sa" ]; then
          fixture_matches=$((fixture_matches + 1))
        else
          fixture_mismatch=$((fixture_mismatch + 1))
        fi
      else
        fixture_missing=$((fixture_missing + 1))
      fi
    done <<EOF
$UNION_FIXTURES
EOF
    if [ "$fixture_total" -gt 0 ]; then
      if [ "$fixture_matches" -eq "$fixture_total" ]; then
        green "  ✅ Fixture: ${fixture_matches}/${fixture_total} checksums match (inputs stable)"
        PASS=$((PASS + 1))
      else
        yellow "  ⚠️  Fixture: ${fixture_matches}/${fixture_total} match (mismatch ${fixture_mismatch}, missing-in-one-side ${fixture_missing})"
        WARN=$((WARN + 1))
      fi
    else
      yellow "  ⚠️  Fixture: no fixture files found to compare（整份快照 .project-knowledge/ 或提供 snapshot-manifest.json）"
      WARN=$((WARN + 1))
    fi
  fi
fi

# ═══ Dimension 5: Output section count stability ═══
sections_a=$(find "$SNAPSHOT_A" -type f -name "*.md" -exec grep -c "^## " {} \; 2>/dev/null | awk '{s+=$1}END{print s+0}' || true)
sections_b=$(find "$SNAPSHOT_B" -type f -name "*.md" -exec grep -c "^## " {} \; 2>/dev/null | awk '{s+=$1}END{print s+0}' || true)
sections_a=${sections_a:-0}; sections_b=${sections_b:-0}
if [ "$sections_a" -gt 0 ] && [ "$sections_b" -gt 0 ]; then
  delta=$((sections_b - sections_a))
  abs_delta=${delta#-}
  if [ "$abs_delta" -le 1 ]; then
    green "  ✅ Output sections: ${sections_a} → ${sections_b} (Δ${delta} ≤ 1)"
    PASS=$((PASS + 1))
  else
    yellow "  ⚠️  Output sections: ${sections_a} → ${sections_b} (Δ${delta} > 1)"
    WARN=$((WARN + 1))
  fi
else
  yellow "  ⚠️  Output sections: insufficient data"
  WARN=$((WARN + 1))
fi

echo ""
echo "========================================"
echo " Verdict"
echo "========================================"
echo " Passed:  $PASS/5"
echo " Warning: $WARN/5"
echo " Failed:  $FAIL/5"
echo ""

if [ "$FAIL" -gt 0 ]; then
  red "❌ RELIABILITY CHECK FAILED"
  exit 2
elif [ "$WARN" -gt 2 ]; then
  yellow "⚠️  RELIABILITY LOW — ${WARN}/5 warnings, investigate"
  exit 1
elif [ "$WARN" -gt 0 ]; then
  yellow "⚠️  RELIABILITY ADEQUATE — ${WARN}/5 minor warnings"
  exit 1
else
  green "✅ RELIABILITY HIGH — all dimensions within threshold"
  exit 0
fi
