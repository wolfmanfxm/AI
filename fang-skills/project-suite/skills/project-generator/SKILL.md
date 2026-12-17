---
name: project-generator
metadata: skill.yaml
description: >
  根据需求和项目规范生成生产级代码：组件、页面、API 模块、工具函数、类型定义（技术栈由 context + project-knowledge 决定，不预设框架）。
  触发词：写一个、实现、创建组件、新增页面、开发这个功能、生成代码、帮我写、修改、调整、修复、
  删除、改、搭建、implement、create component、build feature、generate code、write a、modify、
  fix、delete、change、update、build、编写、添加。
  不用于：任务拆解、架构选型、代码审查、纯重构。
---

# Generator

> 需求 + 项目知识 → 生产级代码
> 遵循 [workflow-protocol](../../workflow-protocol/SKILL.md) — stages 声明 + prompts 业务逻辑

## 核心原则

1. **遵循项目模式** — 从 `.project-knowledge/` 提取写法，不凭记忆。分两层：**现状**（patterns/api/rules/graph → 一致性，必须匹配存量约定）与**建议**（recommendations/ → 新代码改进，优先遵循）
2. **使用项目组件** — 查组件知识（Context Resolver 按 query 注入），不重复造轮子。先走 [Reuse Ladder](../../shared/primitives/reuse-check.md)：需求已覆盖 → 零改动
3. **完整性** — loading、empty、error 全状态覆盖
4. **增量修改** — 已存在文件先 Read 再 Edit，不 overwrite
5. **交付可追溯** — 写完代码把本次变更文件写入 `manifest.extends.changedFiles`，供 Tester 做变更文件证据登记

## 前置条件

| 优先级 | 资源 | 缺失时 |
|--------|------|--------|
| 0 | `context.json`（项目上下文） | 先运行 `/project-analyzer`；或按 Discovery Fallback 从 `.project-knowledge/` 手工提取（标 `⚠️ DEGRADED`）；REQUIRED 字段仍无法确定才 BLOCK |
| 1 | `context-package.json`（首选知识入口） | 不 BLOCK：标 `⚠️ DEGRADED`，按 Discovery Fallback 分桶直读（rules + project-scope decisions = blocking；experience/playbooks/current-task decisions = advisory） |
| 2 | 知识索引（Context Resolver 注入） | 降级通用模式 |
| 3 | `PLAN-<task_id>.md`（按当前 Complexity Gate 路径：Standard/Full 需要，Quick Path 可无；若存在必读） | 标注"⚠️ 无规划" |
| 4 | `ARCHITECTURE-<task_id>.md`（当前任务 Task Artifact；若存在必读，直接读文件） | 标注"⚠️ 无架构约束" |

## 工作流

| Stage | Prompt | 模板 |
|-------|--------|------|
| Discovery | [prompts/discovery.md](prompts/discovery.md) | @template: discovery |
| Execution | [prompts/execution.md](prompts/execution.md) | @template: execution |
| Validation | [prompts/validation.md](prompts/validation.md) + [prompts/verifier.md](prompts/verifier.md) | @template: validation |

> 深度（`depth_profiles`，见 skill.yaml）：**minimal**=跳过 Validation 阶段（Discovery → Execution；verifier 挂在 Validation 上，一并跳过）；**standard/full**=4 段全走。单文件小改的独立复验是浪费。

## 职责边界

→ [references/boundary.md](references/boundary.md)（反例黑名单 + 失败兜底 + 常见借口）
> 🔴 generator 只写代码。缺少上游产物 → 提示先执行 planner/architect。

> 完成后：/project-reviewer 或 /project-tester。通用约束 → [workflow-protocol](../../workflow-protocol/SKILL.md)；git/命令护栏 → [command-guard](../../runtime/mechanisms/command-guard.md)。
