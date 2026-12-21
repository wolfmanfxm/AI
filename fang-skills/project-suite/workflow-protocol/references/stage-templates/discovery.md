# Stage Template: Discovery

> Suite 拥有（Protocol）。Skill 通过 `@template: discovery` 引用，只需提供 Actions/Exit/Failure。

## Task Resolution（Step 0 — 所有 Skill 强制，先于一切文件读取）

> 没有 task_id，就会读到别的任务的 session / context-package / snapshot。
> 权威协议：[task-identity.md](../../../runtime/mechanisms/task-identity.md)

```
1. 显式 task_id（参数或 $PS_TASK_ID）→ 先校验存在且可恢复（completed / abandoned 拒绝）
2. 用户说「继续 X」→ task-registry.sh list 按 goal 匹配
3. 恰好一个 active 任务，且请求目标与它的 goal 一致 → 使用（打印一行确认，不阻塞）
4. 恰好一个 active 任务，但请求目标是另一件事 → AskUserQuestion「继续 <旧 goal> / 新建」
5. 多个 active 任务 → 列出 id + goal + 最后活跃时间 → AskUserQuestion 选择（含「新建」）
6. 无 active 任务 → 记下待创建任务的 goal / slug；由随后的 runtime-run.sh start 创建
7. 用户确认本阶段输入后 → runtime-run.sh start（创建/恢复 Run + 单写者锁 + 运行指针）
   - 恢复旧任务 → `--task-id <id>`；确认新建 → `--new-task --goal <goal>`
   - Runtime **不会**自动复用唯一 active 任务：不给任务身份也不给 `--new-task` 会直接拒绝
```

Step 0 的 1–6 是**只读解析**；第 7 步才是登记（任何项目级写入之前）。

> **单一 active 任务 ≠ 当前用户意图。** 请求目标与任务 goal 不一致时不得自动接管，
> 否则昨天未关闭的任务会把今天的新需求吞掉。

> **History Recall（按需）**：用户明确要求回顾以前的工作、要求继续历史任务、或当前问题疑似与已解决问题的重复时，
> 按 [task-identity.md 的 History Recall](../../../runtime/mechanisms/task-identity.md) 三阶段读取
> （Search → Timeline → Details）。普通新任务**不**扫描历史，也不把历史全文注入 context。

> **Task Context Read Contract**：读任务事实前先按 [state.md 的 Task Context Read Contract](../../../runtime/state/state.md)
> 定位权威来源。没有 Planner 的任务没有 PLAN——对应事实若标「无统一权威」，显式问用户，不得把推断当已确认。

**适用范围**：除 **Dispatcher 类 Skill**（`pipeline-orchestrator`）外的所有 Skill。
Dispatcher 不创建自己的 Run，也不调用 `runtime-run.sh start`；但它必须在 Discovery 里
**绑定一个目标 `task_id`**（选择已有任务，或经用户确认 goal 后 `task-registry.sh create`），
通过 `PS_TASK_ID` 传给后续 Skill。绑定 Task 不等于创建 Run。

此步完成前**禁止**写入任何任务级文件（session / context-package / snapshot / pipeline-state）。
任务级路径一律带 `<task_id>`，项目级（state.json / 知识目录 / analyzer 根产物）不带。

> **唯一入口**：`bash shared/scripts/runtime-run.sh start <project-root> --skill <name> (--task-id <id> | --new-task --goal ...)`
> 一次完成 task 恢复/创建 + 单写者锁 + 运行指针（见 workflow-protocol 的 Terminal Record）。
>
> **时序**：Task Resolution（只读）先于一切文件读取；**运行登记 `start` 在用户确认本阶段输入
> （范围 / 模式 / 目标）之后、任何项目级写入之前**执行。已有任务传 `--task-id`，新任务传
> `--new-task --goal`（必要时 `--slug`）。锁被占用 / stale → 🔴 BLOCKED，不得无锁写项目级知识。
>
> 正常运行由 Skill Discovery 调用；Host Hook **不创建 Task / Run**（它拿不到用户确认后的
> task / goal / 范围）。运行登记仍在 Discovery 内完成，**不能**等到 Delivery——否则中途退出
> 的运行在指标里不存在。

## Task-scoped 读取时序（Existing Task vs Pending New Task）

Task Resolution 解析出的 `task_id` 决定任务级产物路径。**统一 Discovery 流程，不意味着统一 Discovery 产物**——
Pending New Task 在 `runtime-run.sh start` 返回 task_id 之前没有合法的任务目录，不能假设任务级产物存在。

```
Existing Task:
  解析出 task_id → 读取该任务的 task-scoped 产物（runtime/tasks/<task_id>/...）

Pending New Task:
  用户确认本阶段输入前：
    - 允许项目级只读探查（.project-knowledge 根、rules/、patterns/、按 scope 判定的项目级 decisions 等）
    - 不读不写 runtime/tasks/<task_id>/...（task_id 尚未创建）
  用户确认后 runtime-run.sh start 返回 task_id：
    - 使用返回的 task_id 解析任务级上下文与产物
    - 任务级产物不存在 → 按当前 Skill 的 Discovery Fallback 降级并在报告标注（不得静默假读）
```

> 本规则适用于模板的所有消费者；不改变 Task 创建机制，也不要求 Orchestrator/Dispatch 之外引入新引擎。
>
> **Skill 的 Discovery Actions 必须按此二分**：Existing Task 的 task-scoped 读取在 Task Resolution 之后；
> Pending New Task 的 Context Package / PLAN / ARCHITECTURE 读取必须放在 `runtime-run.sh start` 成功之后
> （作为 start 之后的显式步骤），不得前置到登记之前。无 task_id 时不得读取其他 Task 的 Architecture / Context Package。

## Standard Contract

| Field | Value |
|-------|-------|
| Entry  | 用户触发 {skill_name} 需求（匹配触发词） |
| Input  | 参见 skill.yaml `interface.inputs` — P0 缺失则 BLOCKED |
| Output | **当前 Skill 定义的 Discovery 输出**（通常为 `runtime/tasks/<task_id>/manifest-<skill>.json` 的 discovery checkpoint）+ 阶段确认产物（如任务级 `analysis-config.json` 草稿）。`runtime/tasks/<task_id>/discovery.json` **仅属于 Analyzer**，不是通用 Discovery 契约 |
| Recovery | 读**当前 Skill 的实际 Discovery 产物**（`runtime/tasks/<task_id>/manifest-<skill>.json`；Analyzer 为 `discovery.json`）。**不得仅凭文件存在就跳过**：只有同时满足下节「Discovery confirmed 标记」四条件才跳过信息收集；否则重新走 Discovery（已有确认值展示给用户复核） |

> ⚠️ Discovery **不写项目级 `manifest.json` / `analysis-config.json`**：
> 前者的 status 反映知识库状态（不是某次运行的阶段），后者是长期用户配置。
> 一次探针/取消不得改写它们；配置草稿在 Delivery 由 `analysis-config-merge.mjs` 合并（带备份）。

## Discovery confirmed 标记（Recovery 依据）

用户确认 Discovery 输入（Goal / Scope / 范围 / 模式）后、进入下一阶段前，Skill 写/更新
`runtime/tasks/<task_id>/manifest-<skill>.json`，最小阶段标记：

```json
{
  "task_id": "task-20261109-user-approval",
  "status": "confirmed",
  "generatedBy": "project-planner",
  "extends": {
    "discovery": {
      "status": "confirmed",
      "confirmedAt": "2026-11-09T10:00:00Z"
    }
  }
}
```

**Recovery 只有同时满足以下四条件才跳过信息收集，直入 CHECKPOINT**：

1. `task_id` 匹配（manifest 路径在 `runtime/tasks/<task_id>/` 下，且 manifest 内 `task_id` 一致）
2. `generatedBy` 匹配当前 Skill
3. `extends.discovery.status === "confirmed"` 且 `confirmedAt` 非空
4. 用户本次没有提出需要重新确认的 Goal / Scope 变化（不确定 → 重新确认）

任一不满足 → 不跳过，重新走 Discovery（已有内容展示给用户复核）。不新增 Discovery JSON、不新增 Recovery Engine。

## Custom Fields (Skill Must Provide)

| Field | Description |
|-------|-------------|
| **Actions** | 本 Skill 在 Discovery 阶段的具体步骤（编号列表） |
| **Exit**    | 本阶段退出条件（可验证的断言，如 `framework identified, scope confirmed`） |
| **Failure** | 本阶段失败场景 + 处理策略（用 `→` 连接条件与动作） |

## CHECKPOINT

Discovery 完成后必须 CHECKPOINT → [checkpoint-pattern](../../../shared/conventions/checkpoint-pattern.md)

用户的确认是本阶段的 Gate：未确认 → 不可进入下一阶段。

## 示例：Analyzer 的 Discovery

```markdown
### Stage: Discovery
@template: discovery

| Actions  | 1. Task Resolution（只读，确定沿用/新建任务） 2. 探测技术栈、目录结构、Vault 路径 3. AskUserQuestion 确认项目名/深度/范围 4. runtime-run.sh start（用确认后的 goal 登记 + 加锁） 5. 写任务级 discovery.json + analysis-config.json 草稿 |
| Exit     | framework identified, package manager identified, scope confirmed, 任务级配置草稿已写入（根 manifest/analysis-config 未改） |
| Failure  | 无 package.json → AskUserQuestion 手动指定框架; 权限不足 → 🔴 BLOCKED |
```
