# Discovery — Tester

> @template: discovery

## Actions

0. **解析变更文件清单（Changed Files）** — 按以下顺序，取到即停：
   1. `runtime/tasks/<task_id>/manifest-project-generator.json` 的 `extends.changedFiles`（Generator 已写）
   2. 无 manifest → `git diff --name-only`（只取工作区变更）；需要基线时用 `git diff --name-only <base>...HEAD`
   3. 仍为空 → 请用户提供变更文件列表
   记录清单并在 CHECKPOINT 展示；清单缺失 → 标 `⚠️ 无变更文件清单`，只能按 AC 驱动测试
1. **Context Resolver** → [Context Resolver](../../../runtime/contracts/context-resolver.md)：查询已有 conventions（测试框架/命名/目录）→ 自动适配
2. 读 `PLAN-<task_id>.md > # Acceptance Criteria` → 提取每条 AC 为测试目标
3. 检测测试框架：扫描 `package.json` devDependencies（jest/vitest/mocha/playwright）
4. 定位测试目录和命名约定（从项目现有测试提取，如 `__tests__/` 或 `.test.*` / `.spec.*` 后缀）
5. CHECKPOINT — 展示测试策略（框架/目录/命名/变更文件清单/AC→用例映射）

## Exit

- 变更文件清单已确定（或显式标注 `⚠️ 无变更文件清单`）
- 测试框架已确定
- 测试目录和命名约定已确定
- AC→用例映射已建立
- 用户确认测试策略

## Failure

| Condition | Action |
|-----------|--------|
| 检测不到测试框架 | 扫描 `package.json` devDependencies → 默认 jest 风格，标注 `⚠️ 未检测到框架` |
| 被测代码不可读或不存在 | 🔴 BLOCKED — 提示用户确认文件路径 |
| 无变更文件清单且 `git diff` 为空 | 标 `⚠️ 无变更文件清单`，仅按 AC 驱动；报告中注明变更文件覆盖无法核对 |

## CHECKPOINT

🔴 CHECKPOINT
