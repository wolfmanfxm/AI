# Delivery — Reviewer

> @template: delivery

## Actions

写入 `.project-knowledge/reports/REVIEW-<task_id>.md`（同一任务一份正式 Review Report）：

1. **问题列表**（按 BLOCKER → HIGH → MEDIUM → LOW 排序）—— 每个 finding 分配 `F-xxx` ID，并标注 `against: AC-xxx`（该 finding 违反哪条 AC，无对应 AC 则标 `against: -`）；附 `evidence`（可复跑命令 + 结果）与 `reproduction`（复现步骤），无法复现时显式标 `UNVERIFIED` + 原因

   Finding 格式：

   ```markdown
   #### 🔴 F-001 · <一句话问题>
   - **轴**: 正确性 · **位置**: `src/x.ts:120` · **against**: AC-003
   - **问题**: <成立条件、影响>
   - **证据**: `npm test -- auth.test.ts` → failed（或 `UNVERIFIED`：原因）
   - **复现**: 1. ... 2. ...（期望 vs 实际）
   - **修复**: <具体可执行建议>
   ```
2. **PRAISE**（值得学习的代码）
3. **AC 对照表**（每条 AC 的 ✅/❌/⚠️ 状态）
4. **审查结论**（PASS / NEEDS_FIX / BLOCKED）
5. **Validation notes**（元审查结果）
6. **Independent QA**（命中触发条件时）——`Missed` / `Confirmed` / `Rejected` 三节；
   未命中 → 标 `[QA SKIPPED: 未命中触发条件]` 或 `[QA SKIPPED: 原因]`
7. **ID Traceability 检查**（写入 REVIEW-<task_id>.md 后执行）——运行
   `bash shared/scripts/check-artifacts.sh .project-knowledge`，读取
   `.project-knowledge/artifact-consistency-report.md` 的 `## 5. ID Traceability` 段：
   - 该检查按 Task 分组，只在同一 Task 的 PLAN / ARCHITECTURE / REVIEW 之间解析 ID（R-/T-/D-/AC-）。
   - 本 Task 报孤立引用（如 `against: AC-xxx` / `implements: D-xxx` 无上游定义）→ 在 REVIEW 的
     **Validation notes** 记录 `⚠️ ID Traceability: <明细>`，补齐引用后复跑确认清零。
   - 无孤立引用 → 在 Validation notes 记一行 `✅ ID Traceability（check-artifacts.sh 按 Task 校验）`。

## Exit

- `REVIEW-<task_id>.md` 写入成功
- 提交 State 更新建议（confidence + history；Dispatcher 统一提交根 state.json）

## Failure

| Condition | Action |
|-----------|--------|
| 写入失败 | 重试一次 → 仍失败标注 `❌ FAILED` |
