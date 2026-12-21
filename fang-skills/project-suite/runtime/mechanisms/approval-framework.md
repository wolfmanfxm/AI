# Approval Framework v1.0

> CHECKPOINT 是审批点。本框架定义审批级别、日志格式和审计追踪。
> yao-meta-skill Governed 模式要求。

## 审批级别

| Level | Trigger | Action | Logged? |
|-------|---------|--------|---------|
| **AUTO_PASS** | confidence ≥ `rules.yaml` 的 `gate.min_confidence_for_pass` | 无需人工确认，直接进入下一阶段 | ✅ 自动记录 |
| **CHECKPOINT** | Decision Boundary（用户决策会改变结果的地方：Goal/Scope 确认、技术选型、冲突裁决） | `AskUserQuestion` — 展示**具体动作/产物**，选项为「按此方案执行 / 调整 / 取消」 | ✅ 用户选择写入 approval_log |
| **GATE** | confidence < `rules.yaml` 的 `gate.requires_review_below` | 强制 Review 后才能继续 | ✅ GATE 触发记录 |
| **BLOCK** | confidence < `rules.yaml` 的 `gate.blocks_downstream_below` | 拒绝下游执行 | ✅ BLOCK 原因记录 |
| **MANUAL_OVERRIDE** | 用户主动覆盖 GATE/BLOCK | AskUserQuestion 确认覆盖 | ✅ 覆盖理由记录 |

## 审批粒度（Checkpoint 展示什么）

用户批准的是**具体执行动作**，不是抽象的「继续」：

- CHECKPOINT 的 `AskUserQuestion` 必须列出：将要执行的**动作**（改动哪些文件 / 做什么操作 / 范围）与**产物**（写入路径 / 预期结果），以及关键风险或不可逆点。
- 选项语义为「按此方案执行 / 调整 / 取消」；不得只给没有载荷的「继续」。
- 用户选「按此方案执行」时，批准的对象就是问题里展示的那组动作；问题为空泛描述时不得记为已批准，须先补全具体动作再问。

## 审批日志格式

每次审批决策由 Skill 写入**收尾报告的 State 更新建议**（`approval_log` 条目），
由 Dispatcher 串行提交到根 `state.json` 的 `approval_log` 数组。Skill 不直接写根 `state.json`：

```json
{
  "approval_log": [
    {
      "timestamp": "2026-08-04T15:30:00Z",
      "skill": "project-analyzer",
      "stage": "discovery",
      "level": "CHECKPOINT",
      "decision": "continue",
      "confidence_at_decision": 90,
      "user_override": false,
      "reason": ""
    }
  ]
}
```

## 审计追踪

`shared/scripts/check-approval-audit.sh` 验证：

| Check | Rule |
|-------|------|
| Stage 完整性 | 每个 stage 有对应 CHECKPOINT 记录 |
| GATE 合规 | confidence < requires_review_below → 必须有 Review 记录或 MANUAL_OVERRIDE |
| BLOCK 合规 | confidence < blocks_downstream_below → 必须被 MANUAL_OVERRIDE 覆盖，不能跳过 |
| 覆盖理由 | MANUAL_OVERRIDE 必须有非空的 reason 字段 |

## 审批流

```
Stage: Discovery
  │
  ├─→ confidence ≥ 90 → AUTO_PASS → 进入 Execution
  ├─→ confidence 70-89 → CHECKPOINT → 用户选择
  └─→ confidence < 70 → GATE → 强制 Review 或 MANUAL_OVERRIDE

Stage: Execution
  │
  ├─→ confidence ≥ 95 → AUTO_PASS → 进入 Validation
  ├─→ confidence 70-94 → CHECKPOINT → 用户选择
  └─→ confidence < 70 → GATE

Stage: Validation
  │
  ├─→ PASS → AUTO_PASS → 进入 Delivery
  ├─→ NEEDS_FIX → CHECKPOINT → 用户选择"修复"/"记录后继续"
  └─→ BLOCKED → BLOCK → 必须修复
```
