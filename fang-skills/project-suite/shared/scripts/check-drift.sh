#!/bin/bash
# Drift Detector v1.0
# Checks for contract drift: when a skill's actual behavior diverges from its declared contract.
#
# Checks（本脚本只做**静态**可判定的事）：
#   1. produces 声明存在且非空 —— ⚠️ **不验证**「是否真的产出」，见下方 Drift 1 注释
#   2. SKILL.md description vs produces —— 描述声明的能力是否超出 produces
#   3. Referenced files still exist — prompt/reference 链接是否死链
#   4. Stage count vs template — 阶段数是否在合理区间
#   5. @adapter 引用 vs adapter-registry（domain + operation 级解析，错误 → DRIFT）
#   6. Capability Seam 验收的 Consumer 维度：optional 无消费 → POC；formal 无消费 → 声明未消费（WARN）
#      （Integration Test 无法静态判定，不打印无依据的 ✅）
#
# ⚠️ Drift 1/2/5 都曾是无依据的假检查：Drift 1/5 在没有任何比对的情况下打印 ✅，
#    Drift 2 只取到 `description: >` 这一行、关键词永不命中。现三者要么真查、要么明确降级为
#    「仅声明存在性」，不再输出无依据的 ✅。
#
# Usage: bash shared/scripts/check-drift.sh

set -euo pipefail
# 内部错误（set -e 下未保护的命令返回非 0）→ exit 2，与「发现 drift」exit 1、「无 drift」exit 0 区分。
trap 'echo -e "\033[31m  ❌ Internal checker error — 未保护命令在 set -e 下返回非 0\033[0m" >&2; exit 2' ERR
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SUITE_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
SKILLS_DIR="${DRIFT_SKILLS_DIR:-$SUITE_ROOT/skills}"
ADAPTER_REGISTRY="${DRIFT_ADAPTER_REGISTRY:-$SUITE_ROOT/runtime/tool-adapters/adapter-registry.yaml}"

red() { echo -e "\033[31m$1\033[0m"; }
yellow() { echo -e "\033[33m$1\033[0m"; }
green() { echo -e "\033[32m$1\033[0m"; }

DRIFT_COUNT=0; PASS=0; WARN=0

# 取 SKILL.md frontmatter 里 description 的**完整多行块**（YAML `>` 折叠块）。
# ⚠️ 必须取**完整折叠块**：只 grep `description:` 行只能拿到 `description: >` 本身，
#    折叠块内容一行都没取到 → Drift 2 的关键词永不可能命中。
skill_description() {
  awk '
    /^description:/ { in_d=1; sub(/^description: *>?[ ]*/, ""); print; next }
    in_d && (/^[a-z]+:|^---/) { exit }
    in_d { sub(/^[ ]+/, ""); print }
  ' "$1" 2>/dev/null || true
}

# 剥掉「负边界」段：`不用于：…` / `不适用于：…` / `Not for: …` 起至块尾。
# 负边界是**故意声明不做什么**，其中的关键词（如 Architect 的「不用于…直接实现代码」中的「代码」）
# 不代表产出能力。不剥掉的话，一旦给 description 加负边界，Drift 2 就会把正确声明误报成 drift。
strip_negative_boundary() {
  sed -E '/^[[:space:]]*(不用于|不适用于|Not for)[[:space:]]*[:：]/,$d'
}

echo "========================================"
echo " Drift Detection Report"
echo "========================================"
echo ""

for skill_dir in "$SKILLS_DIR"/*/; do
  skill=$(basename "$skill_dir")
  yaml="$skill_dir/skill.yaml"
  md="$skill_dir/SKILL.md"
  [ ! -f "$yaml" ] && continue

  echo "--- $skill ---"

  # Drift 1: produces 声明存在且非空。
  # ⚠️ 这里**不验证**「是否真的产出交付物」——实际交付物只在**跑过的项目**里存在
  #    （PLAN.md 只在跑过 planner 的项目里才有），静态仓里无法判定。该断言的正规归属是
  #    eval 仓的 benchmark（见 docs/eval-contract.md 的分工）。
  #    仅打印声明存在性，不打印无依据的 ✅「比对通过」。
  produces=$(grep "^produces:" "$yaml" | sed 's/.*\[\(.*\)\].*/\1/' || echo "")
  if [ -z "$produces" ]; then
    yellow "  ⚠️  No produces declared"
    WARN=$((WARN+1))
  else
    echo "  ℹ️  produces: [$produces]（仅声明存在性；交付物是否真的产出属 eval 仓职责）"
  fi

  # Drift 2: description 声明的能力是否超出 produces
  #          先取**完整**折叠块，再剥掉负边界段（见上方 strip_negative_boundary 的说明）。
  #
  # ⚠️ 关键词必须是**生产性措辞**，不能是裸的「代码 / Code」：
  #    裸关键词会一次报出多条**误报**（analyzer/documenter/reviewer/tester）——
  #    它们的描述里出现「代码」是因为**对代码做事**（审查代码、为代码写文档/测试），
  #    而非**产出代码**。故收紧为明确的生产性短语。
  desc=$(skill_description "$md" | strip_negative_boundary)
  if printf '%s' "$desc" | grep -qE "生成代码|写代码|实现代码|编写代码|产出代码|新增代码|generate code|write code|implement code"; then
    if ! echo "$produces" | grep -q "Code\|RefactoredCode"; then
      yellow "  ⚠️  Description 声称产出代码，但 produces ≠ [Code]"
      DRIFT_COUNT=$((DRIFT_COUNT+1))
    fi
  fi
  # 同类收紧：裸「文档 / document」会把「读文档」「文档已更新」也算进来 → 只看生产性措辞
  if printf '%s' "$desc" | grep -qE "生成文档|编写文档|产出文档|写文档|generate docs|write documentation"; then
    if ! echo "$produces" | grep -q "Documentation"; then
      yellow "  ⚠️  Description 声称产出文档，但 produces ≠ [Documentation]"
      DRIFT_COUNT=$((DRIFT_COUNT+1))
    fi
  fi

  # Drift 3: prompt and reference links — do they resolve?
  # ⚠️ 必须覆盖**同目录**相对链接（如 `(prompts/discovery.md)`），不能只查 `../` 开头的；
  #    否则把同目录链接改坏也照报「All SKILL.md links resolve」。
  #    现覆盖一切相对 .md 链接（排除含 `:` 的绝对 URL 与含 `#` 的锚点）。
  dead_links=0
  # while read -r 逐行读：link label 可能含空格（如 [Complexity Gate](...)），for..in $(..) 会按空白拆散导致误报死链。
  while IFS= read -r link; do
    path=$(echo "$link" | sed -E 's/^\[[^]]*\]\(//; s/\)$//')
    # Resolve relative to skill dir
    abs_path="$skill_dir/$path"
    if [ ! -f "$abs_path" ]; then
      dead_links=$((dead_links+1))
    fi
  done < <(grep -ohE '\[[^]]*\]\([^):#]*\.md\)' "$md" 2>/dev/null || true)
  if [ "$dead_links" -gt 0 ]; then
    yellow "  ⚠️  ${dead_links} dead link(s) in SKILL.md"
    DRIFT_COUNT=$((DRIFT_COUNT+1))
    WARN=$((WARN+1))
  else
    green "  ✅ All SKILL.md links resolve"
    PASS=$((PASS+1))
  fi

  # Drift 4: stages count — does it match the template expectations?
  stages=$(grep "stages:" "$yaml" | grep -o '\[.*\]' | tr -d '[]' | tr ',' '\n' | wc -l | tr -d ' ' || true)
  min_stages=3; max_stages=7
  if [ "$stages" -ge "$min_stages" ] && [ "$stages" -le "$max_stages" ]; then
    green "  ✅ Stage count: ${stages} (${min_stages}-${max_stages})"
    PASS=$((PASS+1))
  else
    yellow "  ⚠️  Stage count: ${stages} (expected ${min_stages}-${max_stages})"
    WARN=$((WARN+1))
  fi

  # Drift 5 不在此保留：它有两个固有缺陷——
  #   1. 计数错：`grep -A20 "^interface:" | grep "name:"` 会把 inputs 和 outputs 一起数，
  #      无法只取 outputs 数量，match 也无从比对。
  #   2. 重复：「output type → produces Capability」的真检查已在 check-io-connectivity.sh
  #      的第 3 项做了（那才是真正读 type 映射的版本）。此处不再保留一个更弱的副本。
  # 保留这段注释是为了让「为什么少了一项」可追溯，而不是静默消失。

  echo ""
done

echo "========================================"
echo " Adapter Capability Seam Checks (Drift 6-7)"
echo "========================================"

# 解析 adapter-registry.yaml 的 operation 清单（零依赖：awk，不引入 yq）。
# 输出每行：<domain>.<operation> <formal|optional>
list_ops() {
  awk '
    /^  [a-zA-Z_][a-zA-Z0-9_-]*:/ { domain=$1; sub(/:$/, "", domain); in_ops=0; next }
    /^    operations:/            { in_ops=1; next }
    in_ops && /^    [a-zA-Z_]/    { in_ops=0 }
    in_ops && /^      [a-zA-Z_][a-zA-Z0-9_-]*:/ {
      op=$1; sub(/:$/, "", op)
      kind = ($0 ~ /optional:[[:space:]]*true/) ? "optional" : "formal"
      if (domain != "") print domain "." op " " kind
    }
  ' "$ADAPTER_REGISTRY" 2>/dev/null || true
}
OPS="$(list_ops)"
if [ -z "$OPS" ]; then
  # 解析失败必须响亮失败：否则下面的 seam 检查会在空清单上静默输出 ✅（假检查）。
  echo "  ❌ 无法从 $ADAPTER_REGISTRY 解析 operations —— seam 检查失效，拒绝给出结论"
  DRIFT_COUNT=$((DRIFT_COUNT+1))
fi

# Drift 6: @adapter references resolve to a registered domain.**operation**。
# ⚠️ 旧版只查 domain 是否存在，且 mismatch 从不计入 DRIFT_COUNT —— 写错的 operation 既报不出也不阻断。
#    （对齐 SUITE_SPEC §0.1 Runtime Reachability：声明必须能沿真实执行路径找到入口。）
adapter_refs=$(grep -rohE '@adapter:[a-z_]+\.[a-z_]+' "$SKILLS_DIR" --include="*.md" 2>/dev/null | sort -u || true)
adapter_mismatch=0
for ref in $adapter_refs; do
  target="${ref#@adapter:}"
  if ! printf '%s\n' "$OPS" | awk '{print $1}' | grep -qx -- "$target"; then
    echo "  ❌ Unregistered adapter reference: $ref（domain.operation 不在 adapter-registry.yaml）"
    adapter_mismatch=$((adapter_mismatch+1))
    DRIFT_COUNT=$((DRIFT_COUNT+1))
  fi
done
if [ "$adapter_mismatch" -eq 0 ] && [ -n "$adapter_refs" ]; then
  echo "  ✅ All @adapter: references resolve to registered operations ($(printf '%s\n' "$adapter_refs" | wc -l | tr -d ' ') unique)"
  PASS=$((PASS+1))
elif [ -z "$adapter_refs" ]; then
  echo "  ℹ️  No @adapter: refs yet (P0-P2 migration pending)"
fi

# Drift 7: Capability Seam 验收的机器可判维度（见 runtime/tool-adapters/adapter-protocol.md）——
#   Contract + Provider 由「已注册」体现；Consumer 由 skills 中真实 @adapter:<domain>.<op> 引用体现。
#   规则：
#     - optional operation 无 Consumer → Optional/POC，不计入正式能力（不报错，这正是 Graphify 的定位）
#     - formal operation 无 Consumer   → ⚠️ 声明未消费：不是「已接入的正式能力」，应补 Consumer 或标 optional
#   第 4 项 Integration Test 无法静态判定：不打印无依据的 ✅，由端到端自检/eval 提供证据。
seam_consumed=0; seam_optional=0; seam_unconsumed=0
DOMAINS=$(printf '%s\n' "$OPS" | awk '{print $1}' | cut -d. -f1 | sort -u || true)
while read -r domain; do
  [ -n "$domain" ] || continue
  optional_list=""
  unconsumed_list=""
  # ⚠️ pipefail 下 grep 无匹配返回 1，会经 set -e 中止整个脚本 → 必须 `|| true` 接住（计数仍是 0）。
  op_kinds=$(printf '%s\n' "$OPS" | grep -E "^${domain}\." || true)
  while read -r target kind; do
    [ -n "$target" ] || continue
    op="${target#*.}"
    consumers=$( { grep -rlE "@adapter:${domain}\.${op}([^a-zA-Z0-9_]|$)" "$SKILLS_DIR" --include="*.md" 2>/dev/null || true; } | wc -l | tr -d ' ' )
    if [ "${consumers:-0}" -gt 0 ]; then
      seam_consumed=$((seam_consumed+1))
    elif [ "$kind" = "optional" ]; then
      seam_optional=$((seam_optional+1))
      optional_list="${optional_list:+$optional_list, }${op}"
    else
      seam_unconsumed=$((seam_unconsumed+1))
      unconsumed_list="${unconsumed_list:+$unconsumed_list, }${op}"
      WARN=$((WARN+1))
    fi
  done <<EOF
$op_kinds
EOF
  [ -n "$optional_list" ] && echo "  ℹ️  Optional/POC（无 Consumer，不计入正式能力）：${domain}(${optional_list})"
  [ -n "$unconsumed_list" ] && echo "  ⚠️  声明未消费（补 Consumer 或标 optional 后才算正式能力）：${domain}(${unconsumed_list})"
done <<EOF
$DOMAINS
EOF
if [ -n "$OPS" ]; then
  echo "  Seam 状态：正式已消费 ${seam_consumed} · Optional/POC ${seam_optional} · 声明未消费 ${seam_unconsumed}"
  echo "  ℹ️  Integration Test（Consumer 经 Provider 拿到有效结果）无法静态判定，须由端到端自检/eval 提供证据"
fi

echo " Summary"
echo "========================================"
echo " Passed:  $PASS"
echo " Warnings: $WARN"
echo " Drifts:  $DRIFT_COUNT"
echo ""

if [ "$DRIFT_COUNT" -gt 0 ]; then
  yellow "⚠️  DRIFT DETECTED — ${DRIFT_COUNT} potential contract drift(s)"
  echo "   Review the warnings above and update skill.yaml/SKILL.md to match."
  exit 1
elif [ "$WARN" -gt 0 ]; then
  yellow "⚠️  NO BLOCKING DRIFT — 0 contract drift(s), but ${WARN} warning(s) above need review（如声明未消费的 adapter operation）"
  exit 0
else
  green "✅ NO DRIFT — contracts match implementation"
  exit 0
fi
