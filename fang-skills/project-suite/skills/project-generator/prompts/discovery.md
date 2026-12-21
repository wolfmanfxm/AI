# Discovery — Generator

> @template: discovery

## Actions

0. **Task Resolution（只读）** — 解析 task_id（[task-identity.md](../../../runtime/mechanisms/task-identity.md)）。
   - 用户指定了 PLAN / 任务 → 匹配对应 task
   - 恰有一个 active 任务、且与本次 PLAN / 需求相符 → 使用（打印一行确认）
   - 恰有一个 active 任务、但本次需求属于另一件事 → `AskUserQuestion` 继续旧任务 / 新建任务
   - 无法匹配且无 active 任务 → 记下待建 goal，由收尾的 `runtime-run.sh start --new-task --goal ... --slug "generator-<timestamp>"` 创建，收尾报告标注 `⚠️ 无上游任务，已自动建任务`
   - 记下解析结果属于 **Existing Task**（已解析到 task_id）还是 **Pending New Task**（task_id 尚未创建）：两者任务级读取时机不同
   - **task_id 未确定前不读任务级路径、不写任何文件**

1. **Context Resolver** → [Context Resolver](../../../runtime/contracts/context-resolver.md)：按 Task Resolution 结果分支
   - **Existing Task**：读 `runtime/tasks/<task_id>/context-package.json` → 拿 rules[]/knowledge[]/guidance[]/recommendations[]
   - **Pending New Task**：`runtime/tasks/<task_id>/` 尚不存在 → **不读任务级路径**；标 `⚠️ DEGRADED` 只读项目级知识（下条 Fallback 的 blocking/advisory 规则同样适用），待 Step 10 `start` 返回 task_id 后再读当前 Task 的 Context Package / PLAN / ARCHITECTURE
   - 🔴 包内 `taskId` 必须等于当前 task_id；不一致 → 拒绝消费（别的任务的知识包）
   - **Fallback（Knowledge Context unavailable）**：若本任务包缺失 → 标 `⚠️ DEGRADED`，按 Compiler 同序判定 scope 后降级直读（**禁止**升级 advisory 为硬约束，**禁止**读根级 legacy `context-package.json`）：
     - **scope 判定与 Compiler 一致**：先看 frontmatter `scope:`；未写时文件名 `ARCHITECTURE-*` 判 task，其余判 project
     - **blocking（硬约束，违反即错）**：`.project-knowledge/rules/` 全部 + `.project-knowledge/decisions/` 中 scope=project 的文件
     - **advisory（参考建议，非强制）**：`.project-knowledge/experience/`、`.project-knowledge/playbooks/` + scope=task 的 decisions——**只读当前 Task 的 `ARCHITECTURE-<task_id>.md`**，不扫其他 Task 的历史决策（其他 Task 的留给 History Recall）

2. **Load current task Architecture Artifact** — `.project-knowledge/decisions/ARCHITECTURE-<task_id>.md`（若存在，`@adapter:filesystem.read` / 直接 Read）；它是当前 Task 的架构决策依据，属于 Task Artifact，不依赖 Context Package（即使知识包早于该文件生成也必须读）。
   - **Existing Task**：Task Resolution 后直接读取当前 task_id 的 Architecture，且只读当前 Task
   - **Pending New Task**：task_id 尚未创建 → **此步不读**；待 Step 10 `start` 返回 task_id 后读取当前 Task 的 Architecture
   - 不存在 → 标注 `⚠️ 无架构约束`，继续执行。**不得**读取其他 Task 的 `ARCHITECTURE-*`

3. **Load blocking rules** — context-package.json 的 rules[]（type=rule + project-scope decision）→ 生成时必须遵守，违反即错。

4. **Load applicable patterns/components/API** — context-package.json 的 knowledge[] → 套用模式。

5. **Load recommendations** — context-package.json 的 recommendations[]（type=recommendation）→ 应然建议（新代码改进方向），**非 blocking**。现状 facts 见 knowledge[]/rules[]；两者冲突时，**新代码遵循「建议」，理解存量代码看「现状」**。

6. **Reuse Check**（不搜索代码库，先查结构化知识）→ [Reuse Ladder](../../../shared/primitives/reuse-check.md)：
   - `findNode("component", <目标>)` → **完全覆盖 → `[REUSE]` 零改动**（已有组件已覆盖，不新建冗余组件）
   - 相近 → **`[EXTEND]`** 加 prop/slot/config，不复制粘贴
   - `findNode("api", <目标>)` → 已存在 → 直接 import，不复创建
   - 仅「语义确实不同」才进入生成流程（`[CREATE]`，复用已有子件）

7. 代码存在性检查 → [references/code-audit.md](../references/code-audit.md)

8. 找类似实现：grep 同模块其他页面的 import/组件使用方式，确认技术栈和模式

9. CHECKPOINT — 展示过滤后改动范围（新建/修改文件清单 + 每文件预估行数 + REUSE 标注）

10. **运行登记 + 单写者锁（唯一入口）** — 用户确认改动范围后调用：
   ```bash
   # 恢复已有任务
   bash shared/scripts/runtime-run.sh start <project-root> --skill project-generator \
     --task-id <task_id> --goal "<确认后的 goal>"
   # 无上游任务时的回退
   bash shared/scripts/runtime-run.sh start <project-root> --skill project-generator \
     --goal "generate <scope>" --slug "generator-<timestamp>" --new-task
   ```
   → 输出 `TASK_ID` / `RUN_ID` / `STARTED_AT`，写入本次运行上下文。

11. **Task-scoped 读取（仅 Pending New Task）** — `start` 返回 `task_id` 后，才可以读取当前 Task 的
    Context Package（`runtime/tasks/<task_id>/context-package.json`，缺失按 Step 1 Fallback 降级）、
    `PLAN-<task_id>.md`、`ARCHITECTURE-<task_id>.md`（若存在；不存在标 `⚠️ 无架构约束`）。
    **不得**读取其他 Task 的 Architecture / Context Package / PLAN。

12. **写 Discovery confirmed 标记** — 写 `runtime/tasks/<task_id>/manifest-project-generator.json`（已有则更新）：
    `task_id`、`status: confirmed`、`generatedBy: project-generator`、`extends.discovery: { status: confirmed, confirmedAt: <ISO8601> }`
    —— Recovery 只在四条件同时满足时才跳过信息收集（见 [discovery 模板](../../../workflow-protocol/references/stage-templates/discovery.md)）。

## Exit

- 用户确认改动范围（文件清单 + 预估行数 + REUSE 标注）
- `runtime/tasks/<task_id>/manifest-project-generator.json` status = confirmed（含 `task_id` + `extends.discovery: { status: confirmed, confirmedAt }`）
- `TASK_ID` / `RUN_ID` 已确定（`runtime-run.sh start` 已执行）

## Failure

| Condition | Action |
|-----------|--------|
| `context.json` 缺失 | 从 `.project-knowledge/` 手工提取（读 index.md + architecture/） |
| Graph 不可用（graph.json 缺失） | grep import 手动分析依赖 → 标注 `⚠️ 无 Graph` |

## CHECKPOINT

🔴 CHECKPOINT — 展示改动范围，用户确认后进入 Execution
→ [checkpoint-pattern](../../../shared/conventions/checkpoint-pattern.md)
