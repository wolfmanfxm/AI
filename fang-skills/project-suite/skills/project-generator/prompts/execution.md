# Execution — Generator

> @template: execution
> Session Snapshot: 每个文件生成后写入 `.project-knowledge/.sessions/<task_id>/project-generator/state.json` → 跨 session resume
> 前置：Discovery 已完成 Task Resolution，`task_id` 已知。

## Actions

### Phase 1: Candidate Generation

```
读 `runtime/tasks/<task_id>/context-package.json`（pattern + component）→ `@adapter:filesystem.search "similar implementation" workspace/` → 提取模式 → 套用模式生成 → `@adapter:filesystem.write <file>` → Candidate 代码
```

### Phase 2: Verification

→ [prompts/verifier.md](verifier.md)

对每个 Candidate 代码文件执行 Verify：
- V1 Import 可达 → 所有 import 路径指向存在的文件
- V2 组件复用 → graph.json 中无同功能组件
- V3 模式一致 → 风格与 `patterns/` 一致
- V4 类型完整 → 无 any 滥用
- V5 状态覆盖 → loading/error/empty 三态
- V6 非重复 → graph.json 中无同名节点

判定：全部通过 → Accepted → 写入文件。V1/V2 失败 → Rejected → 修正。V3-V6 部分失败 → Accepted + 标注修复建议。

⚡ 每个文件写入后 snapshot: `files_generated: [<ComponentName>.<ext>, ...]` → 中断后跳过已完成文件。

### 1. 知识加载（不读 .md）

读 `runtime/tasks/<task_id>/context-package.json`（Resolver 已编译），分两类：
- **知识**（pattern / convention）：context-package.json 的 knowledge[]
- **结构**（component / api 是否已存在）：查 graph.json（[Graph Query Protocol](../../../runtime/contracts/graph-query.md) 的 findNode）

> 🔴 消费前校验包内 `taskId` == 当前 task_id。不一致 → 拒绝消费（这是别的任务的知识包）。

降级：`runtime/tasks/<task_id>/context-package.json` 缺失 → 兜底直读 `.project-knowledge/rules/`、`decisions/`（project-scope）、`experience/`。**不要读根级 legacy context-package.json**。

### 2-3. Graph 查询 + 参考实现
→ [Graph Query Protocol](../../../runtime/contracts/graph-query.md)
- `findNode("component")` → 已存在 → 标记 `[REUSE]`，输出 import 路径
- `findNode("api")` → 已存在 → 直接 import
- `findProducers(<当前模块>)` → 了解已有上游，复用

### 4. 套用模式生成
- 遵循 context-package.json 的 knowledge[]（pattern）中的编码规范（现状 = 一致性）
- 遵循 context-package.json 的 recommendations[]（应然建议）——新代码优先类型化/拆解等改进方向
- 查 graph.json（findNode component）→ 已有组件直接 import，不重新生成
- 匹配项目约定：缩进/引号/命名/import 顺序

### 5. 自检
→ [references/self-check.md](../references/self-check.md)：
- Import 路径存在性
- 组件未重复生成
- TS 类型完整（无 `any` 滥用）
- loading/empty/error 状态覆盖

🔴 CHECKPOINT — 展示代码摘要（文件清单+关键片段），用户确认后写入

### 6. 记录变更文件（下游追溯输入）

代码写入后，写 `runtime/tasks/<task_id>/manifest-project-generator.json` 的 `extends.changedFiles`：

- 本次新建/修改/删除的**仓库相对路径**（按写入顺序，去重）
- 同时写 `extends.changeSummary`（一句话）
- 与完成报告的 `## Changed Files` 表保持一致

> 这是 Tester 做变更文件证据登记的输入。不写 → Tester 只能靠 `git diff --name-only` 兜底，
> 无法区分「本次变更」与「工作区既有改动」。schema 见 [manifest.schema.json](../../../shared/schemas/manifest.schema.json) 的 `extends.changedFiles`。

## Decision Record

```yaml
decisions:
  - id: REUSE-001
    decision: "表单组件: 使用 <统一表单封装>"
    selected: "<统一表单封装>"
    ignored:
      - { option: "原生表单组件", reason: "不符合项目规范, Reviewer 会标记为 antipattern" }
    reason: "项目 convention, 331 files use it"
    evidence: ["conventions: <统一表单封装> is standard"]
    confidence: 0.96
    risk: "无"
    owner: "generator"
```

## Exit

- 所有代码文件写入成功
- 自检清单全部通过
- confidence 已计算
- Reasoning Report 已生成
- `manifest.extends.changedFiles` 已写入（与完成报告 `## Changed Files` 一致）

## Failure

| Condition | Action |
|-----------|--------|
| 目标文件已存在 | `Read` → diff 理解现状 → `Edit` 增量修改，标注 `[已存在]` |
| 需新增依赖（package.json 未安装） | 使用已有依赖的替代方案 → 标注 `TODO: 安装 {package}` |
| 无类似实现可参考（全新模式） | 使用 `context.json` 项目约定生成 → 标注 `⚠️ 全新模式，建议人工审核` |
| `runtime/tasks/<task_id>/context-package.json` 缺失 | 标 `⚠️ DEGRADED` — 按 Discovery Fallback 分桶直读（不 BLOCK） |

## Confidence Gate

→ [confidence.yaml](../../../runtime/mechanisms/confidence.yaml)：<70 🟠 GATE 必须Review，≥95 🟢 直通
