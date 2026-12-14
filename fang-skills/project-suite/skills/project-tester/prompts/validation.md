# Validation — Tester

> @template: validation

## Checks

| # | Check | Method | On Failure |
|---|-------|--------|------------|
| V1 | AC 逐条覆盖 | 每条 AC 至少 1 个测试用例 | 补全缺失用例 |
| V2 | 边界条件覆盖 | null/undefined/空值/超长 场景有测试 | 补全边界用例 |
| V3 | 测试可执行 | `npx vitest run` 无语法/配置错误 | 修正后重试（最多 2 次） |
| V4 | 无篡改源码 | 测试文件不含被测源码的修改 | 回滚修改 |
| V5 | 覆盖率可度量 | 有明确的覆盖率基线或对比 | 标注"⚠️ 无基线" |
| V6 | 失败性质已分类 | 每条失败标了 `[RED 证据]` / `[潜在Bug]` / 环境错误；`[RED 证据]` 对应到具体 AC | 补分类；环境错误不得计入失败 |
| V7 | 变更文件证据登记（**登记契约，非阻断**） | 每个变更源文件（测试文件除外）在 TEST-REPORT 的「变更文件 → 证据」登记表中出现：有测试/命令证据，或 `UNTESTED` + 原因。**不要求为登记而新增测试**；配置/Schema/文档可登记 validator/build/lint。 | 在 TEST-REPORT 标 `[REPORT GAP]` + 列出未登记文件；**不阻断交付**；不评价覆盖率 |

> **V7 是「变更文件证据登记契约」，不是覆盖率机制，也不是阻断门禁。**
> 它只要求报告如实登记每个变更文件的证据或 `UNTESTED`；不要求新增测试，不改变 V1–V6 的判定，
> 也不阻断交付。阻断条件仍是 V1（AC 未覆盖）、V3（测试不可执行）、V4（篡改源码）。
> 它是否值得长期保留，由四象限评估决定，不由「看起来更完整」决定。

## QA Agent

**触发条件**：关键模块测试（AC >10 或 Risk=HIGH）

**方法**：spawn 独立 agent，仅读测试文件 + AC（不含对话上下文），验证 AC 覆盖完整性

→ [qa-pattern](../../../workflow-protocol/references/qa-pattern.md)

## Output

- 测试文件（按项目测试框架与命名约定）
- `.project-knowledge/reports/TEST-REPORT-<task_id>.md`（覆盖率摘要 + AC 对照表 + **变更文件证据登记表** + QA findings + 失败分析）

## Verification（独立验证子流程，**非 Stage**）

本阶段在 Exit 前加载 [verifier.md](verifier.md)，以 fresh context 执行独立验证（不参与本阶段产出）。

> 依据 `skill.yaml` 的 `verification: { mode: direct-verify }` → 见
> [workflow-protocol · Verification Contract](../../../workflow-protocol/SKILL.md)。
> ⚠️ 上方 `## Checks` 表与本 skill 的 `verifier.md` 检查项**当前内容高度重叠**——两份必须同步改，
> 尚未收敛为单一来源（见 roadmap 已知缺口）。

## Exit

无 CRITICAL 发现（V1–V6：所有 AC 已覆盖，测试可执行，未篡改源码）；V7 证据登记表已产出，
未登记的变更文件在 TEST-REPORT 标 `[REPORT GAP]` + `UNTESTED`（**登记缺口不阻断交付**）。
