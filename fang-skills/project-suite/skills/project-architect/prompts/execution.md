# Execution — Architect

> @template: execution

## Actions

### 0. 查询已有决策：读 context-package.json 的 rules[]（project-scope decision）（先查再设计）

### 按用户意图路由：

### "选什么技术" → 技术选型

→ [prompts/tech-selection.md](tech-selection.md)

1. 列出候选方案（≥2）
2. 构建对比矩阵（维度 ≥3：性能/生态/团队熟悉度/社区活跃度/许可）
3. 标注推荐方案 + 分差说明
4. 输出 ADR 格式决策记录（问题→候选→选择→理由）

### "模块怎么划分" → 模块设计

→ [prompts/module-design.md](module-design.md)

1. 基于现状核实 + Graph 分析结果
2. 设计模块边界（public API / 内部实现）
3. 定义模块间依赖方向（单向依赖、无循环）
4. 输出模块图（mermaid）+ 边界说明

### "API 怎么设计" → API 契约

→ [prompts/api-design.md](api-design.md)

1. 每个 endpoint：method + path + request（params/body/headers）+ response（status/data/errors）
2. 标注幂等性、速率限制、鉴权要求
3. 标注与 Graph 中已有 API 的兼容关系

### 综合设计 → 1→2→3 顺序

每步 CHECKPOINT — 用户确认当前步骤后再进入下一步。

🔴 CHECKPOINT — 展示 ARCHITECTURE-<task_id>.md 摘要（决策数 + 模块图 + API 概要）

## Decision Record

### Decision 风险分级（生成每个 Decision Record 之前）

按 [SKILL.md 的决策风险分级](../SKILL.md#决策风险分级grill--challenge-条件机制) 先判断风险，再决定追问行为：

| 决策风险 | 行为 |
|---------|------|
| **Low** | 正常记录依据（Decision Record）即可，不追问 |
| **Medium** | 先提出 1~3 个关键 Challenge（质疑选型理由），答完即执行 |
| **High** | 逐项 Grill 关键假设（等价 Decision Review），记录用户确认与剩余不确定性 |

- 触发条件与 Low/Medium/High 判据以 SKILL.md 的表格为唯一权威，不在此重复定义。
- Challenge / Grill 的结果写入 Decision Record 的 `reason` 或 `risk`（如「用户确认：… / 剩余不确定性：…」）。
- confidence 统一使用 **0–100**（与 Delivery Frontmatter / evidence-header 一致）。

每个 ADR 输出标准化 Decision Record：

```yaml
decisions:
  - id: ADR-001
    implements: D-003          # 追溯 planner decision
    decision: "状态管理: 使用 Pinia"
    selected: "Pinia"
    ignored:
      - { option: "Vuex", reason: "Vue3 官方不再推荐, TS 支持弱" }
      - { option: "raw reactive", reason: "缺少 devtools/持久化/模块化" }
    reason: "Vue3 官方推荐, TypeScript 支持优于 Vuex, 项目已有 11 stores"
    evidence: ["package.json: pinia 2.1", "src/stores/ 含 11 stores"]
    confidence: 95
    risk: "无"
    owner: "architect"
```

## Verification（Candidate 验证子流程，**非 Stage**）

本阶段的产出先作为 **Candidate**，在 Exit 前加载 [verifier.md](verifier.md)，以 fresh context 执行独立验证；
只有 verifier 判为 **Accepted** 的 Candidate 才能进入 `validation` 阶段或被下游消费。

> 依据 `skill.yaml` 的 `verification: { mode: candidate-verify-accept }` → 见
> [workflow-protocol · Verification Contract](../../../workflow-protocol/SKILL.md)。
> ⚠️ verify **不是** stage：它不参与 stage progression，也不出现在 `interface.stages` 里。

## Exit

- 所有设计决策已记录（ADR 格式）
- 无未 resolve 的 trade-off
- Reasoning Report 已生成
- 用户已确认

## Failure

| Condition | Action |
|-----------|--------|
| 对比矩阵分差 <10%（无明确最优） | 展示完整对比 + 权衡分析 → AskUserQuestion 让用户选择 |
| PLAN-<task_id>.md `# Decision` 为空（无待 resolve 决策） | 自行识别架构决策点 → 标注 `⚠️ 自行识别决策点` |
