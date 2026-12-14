# ADR-007: Instinct 是晋升暂存，不建立独立运行时 Registry

> 状态: Accepted | 日期: 2026-12-14

## 背景

Analyzer 已有完整的 Instinct 链条：Classifier（Phase 6）→ Instinct Extractor（Phase 7）→ Promotion Reviewer（Phase 8）→ Delivery。但 `runtime/registry/instincts.yaml` 同时声称「Generator 直接 Query 此文件」，而：

- 全仓没有任何运行时读取它；Generator 的唯一知识入口是 `context-package.json`（`runtime/knowledge-resolver.md`：Resolver 是唯一检索入口）。
- 该 registry 位于 Suite 仓库，不在项目的 `.project-knowledge/` 下，项目侧即使想读也没有可解析路径。
- Analyzer 实际产出的是 `.project-knowledge/instincts.yaml`，它不在 `knowledge-directories.yaml` 的目录契约里，Compiler 不索引，Promotion Reviewer 不读取，唯一引用它的是 Phase 7→8 的「文件存在」Gate。

这是 SUITE_SPEC §0.1 Runtime Reachability 的典型违反：声明存在、有产出、甚至有 Gate 检查它存在，但没有任何真实消费者。继续保留会让人误以为跨项目 Instinct 已接通 Generator。

## 决策

1. **删除活跃路径上的 `runtime/registry/instincts.yaml`**，归档到 `docs/archive/instincts-registry.design.yaml`，仅作 P3 设计参考，不得被任何 skill / prompt / script 引用。
2. **Instinct Extractor 的输出改为 `.project-knowledge/candidates/instincts.yaml`**。`candidates/` 已在 `knowledge-directories.yaml` 中声明为 `indexed_by_compiler: false, human_readable: true`，因此它受现有 I3「无死产出」契约覆盖，不再是契约外的根级裸文件。
3. **唯一消费者是 Promotion Reviewer**：读取 `candidates/instincts.yaml` 与 `classification-report.yaml` 的 `personal_candidates`，用同一套四档评分产出 `promotion-review.yaml`；人工确认后才写入 Vault。
4. **Generator 不读取 Instinct**。Generator 的知识入口保持单一：`context-package.json`。不新增 Instinct Resolver，不新增第二套 Memory Vault。

## 理由

- 单一权威：知识检索只有一个入口（Resolver），不能再开一条「Generator 直查 registry」的旁路。
- 真实 Consumer：Instinct 的用途是跨项目晋升到 Vault，不是注入单项目生成；Promotion Reviewer + 人工确认才是它的真实消费路径。
- 契约覆盖：放进 `candidates/` 后，现有目录契约、I2/I3 检查、Delivery 契约门禁都能覆盖它；根级 `instincts.yaml` 会逃过所有这些检查。
- 最小改动：不引入新目录、新 Resolver、新 schema；只把产物放到已声明目录并接到已有 Reviewer。

## 后果

### 正面

- 消除一条与架构正面冲突的假声明。
- Instinct 从「有产出、无消费者」变为「有明确消费者 + 人工晋升门禁」。
- `candidates/instincts.yaml` 受 `knowledge-directories.yaml` 的 I3 约束，未来若 Producer 或 Consumer 再断，检查能覆盖到目录级。
- P3 的设计意图保留在 `docs/archive/`，不会因为删除而丢失。

### 负面

- 跨项目 Instinct **不会自动注入 Generator**。如果未来确实需要「组织级 Instinct 直接影响生成」，必须新增 Vault → 项目知识的链路。
- 该链路属于新机制，按 [eval-contract.md](../eval-contract.md) 的准入义务，必须同时给出 Producer、Consumer、Verify 和 mechanism ablation，不能只加一个 Resolver 或 registry。

## 重新考虑的条件

出现以下任一情况时，再评估建立运行时 Instinct 消费链路：

1. 有真实的跨项目消费需求，且能指出 Host 在哪一步读取它；
2. 能定义 `Vault → knowledge-index → context-package` 的完整 Producer/Consumer，并同步 schema 与 E2E；
3. 能用 `mechanism_baseline`（关闭该链路）与 `suite_behavior`（打开）证明它改变了行为。

否则，Instinct 维持「晋升暂存 + 人工确认」的定位。

## 相关

- [knowledge-access.md](../../runtime/contracts/knowledge-access.md) — 两类知识访问边界；知识走 Resolver，结构走 graph-query
- [knowledge-directories.yaml](../../shared/schemas/knowledge-directories.yaml) — `candidates/` 的目录契约
- [instinct-extractor.md](../../skills/project-analyzer/prompts/instinct-extractor.md) — 产出 `candidates/instincts.yaml`
- [promotion-reviewer.md](../../skills/project-analyzer/prompts/promotion-reviewer.md) — 唯一消费者
