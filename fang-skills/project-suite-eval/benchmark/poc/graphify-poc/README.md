# Graphify POC — Symbol Intelligence Provider Evaluation

> 状态：**合成夹具 + 真实 Vue 2.7 / Java 8 项目 arm 均已实测**；剩余缺口是 Vue `@/` 别名/组件传递 import。
> 本目录只回答一个问题：**Graphify 的 symbol/call/reference/impact 能力，是否值得接入
> `project-suite` 的 graph provider 抽象？** 不改变 `graph.json` 的 SSOT，不把 Graphify
> 变成 Suite 的依赖。

## 为什么单独做 POC

- `graph.json` 当前只有 `module/file` 级能力（`capabilities: ["module", "file"]`），
  回答不了「谁调用了这个方法」「改这个方法影响哪些代码」。
- [ADR-002](../../../../project-suite/docs/decisions/ADR-002-delegate-symbol-intelligence.md)
  已决定：symbol 级能力委托外部 provider，Suite 不自研 AST/call graph。
- Graphify 是一个候选 provider。接不接，必须用**同一组标注用例**对比现有模块级基线，
  不能用「设计看起来更先进」当理由。

## 目录

```
graphify-poc/
├── README.md                         # 本文件：runbook + 判定规则
├── cases.json                        # 合成 fixture 的标注用例（grep 可复现）
├── cases.dongfeng-changxing.graphify.json  # 真实项目（Graphify 源码级）用例
├── cases.real-project.template.json  # 真实项目用例模板
├── probe.mjs                         # 图查询 + ground-truth 评分（schema-tolerant）
├── run-selftest.sh                   # 探针自检（不依赖 Graphify）
├── fixture/                          # Vue 2.7 SFC + Java 8 合成夹具
│   ├── src/{api,components,utils,views}/
│   ├── java/src/main/java/com/example/order/
│   └── graphify-out/                 # 真实 graphify 0.9.130 输出（39 nodes / 52 edges）
└── selftest/
    ├── suite-graph.json              # 合成「现有能力」模块图（探针自检用）
    └── graphify-graph.sample.json    # 合成 Graphify 形状图（仅验证 schema 归一化）
```

> ⚠️ `selftest/graphify-graph.sample.json` **不是 Graphify 的真实输出，也不是证据**。
> 它只用来证明 `probe.mjs` 能处理 `source/target/label/confidence` 形状与
> `EXTRACTED/INFERRED` 置信度。真实结论必须来自真实 Graphify 输出。

## 探针怎么工作

`probe.mjs` 把两种图归一化为同一套 `nodes/edges`，再回答三类查询：

| 图来源 | 边字段 | 节点字段 |
|--------|--------|---------|
| suite `graph.json` | `from` / `to` / `relation` | `id` / `label` / `type` / `files[]` |
| Graphify | `source` / `target` / `label` / `confidence` | `id` / `label` / `description` / `file` |

查询语义：

- **callers**：找到 symbol 节点 → 反向查 `calls/invokes/uses/references/...` 边 → 返回调用方 label。
- **references**：找到 symbol 节点 → 返回所有关联边的另一端 label。
- **impact**：file → 所属节点 → 反向 BFS 到 `depth` 层 → 返回消费者 label。
  `excludeTypes` 可在文件级影响分析中排除 `function/method`，避免把「调用链」和「模块影响」混在一起。

退出码：

| 码 | 含义 |
|----|------|
| 0 | 全部用例 pass |
| 1 | 至少一条 fail（答错了） |
| 2 | 无 fail，但有 unsupported（基线答不了） |

> **2 不是错误**。它正是「现有模块级图答不了 symbol 查询」的证据；把它和 fail 分开，
> 避免把「答不了」误报成「答错」。

## 运行

### 1. 探针自检（不需要安装 Graphify）

```bash
cd benchmark/poc/graphify-poc
bash run-selftest.sh
```

预期：

- suite 形状：`pass=3 unsupported=5`（3 条文件级 impact 能答，5 条 symbol 查询答不了），exit 2；
- Graphify 形状：`pass=8`，exit 0。

这只证明探针有判别力，**不证明 Graphify 有效**。

### 2. 真实 Graphify 输出

```bash
# 1) 安装（按 Graphify 官方方式；本地 gsd-graphify skill 记录的是 uv 包名 graphifyy）
uv pip install graphifyy && graphify install

# 2) 在目标项目根目录构建（先用 fixture 验证语言覆盖）
cd ../..   # 回到用例所在的项目根
graphify . --update

# 3) 用探针评分
node <path-to>/probe.mjs \
  --graph graphify-out/graph.json \
  --cases <project-specific-cases.json> \
  --label graphify

# 4) 同一组 cases 跑现有基线
node <path-to>/probe.mjs \
  --graph .project-knowledge/graph.json \
  --cases <project-specific-cases.json> \
  --label suite-baseline
```

> ⚠️ **先确认 CLI 身份**：本地 `gsd-graphify` skill 调用的 `graphify` CLI（uv 包 `graphifyy`）
> 是否就是 `Graphify-Labs/graphify` 的同一实现，需要先用 `graphify --help` 和输出 schema 核对。
> 若官方包名/命令不同，以官方 README 为准；`probe.mjs` 只依赖 graph JSON 的
> `nodes/edges` 形状，不依赖具体安装方式。

### 3. 真实项目的标注用例

不要直接复用 `cases.json`（它是合成 fixture）。按以下步骤为真实项目建 cases：

1. 选 **10–15 个方法**，覆盖 Vue SFC、Java 8、跨模块调用。
2. 用 `grep -rn "<methodName>"` 人工确认调用方/引用方；只把**能 grep 复现**的结果写进 `expected`。
3. 选 **5–8 个文件**，人工列出直接消费者与 2–3 层传递消费者，写 `impact` 用例。
4. 每个用例写 `why`，说明 ground truth 怎么来的。
5. 用 `cases.real-project.template.json` 起手，保存为 `cases.<project>.json`。

> ⚠️ 标注集是 POC 的测量基准。**不要用 Graphify 的输出反向生成 expected**——那是循环论证。

## 判定规则（接入前必须满足）

| 维度 | 门槛 |
|------|------|
| symbol 级 recall | ≥ 0.80（callers + references） |
| symbol 级 precision | ≥ 0.80（允许人工复核后剔除合理噪声） |
| 文件级 impact | 不劣于现有 `findImpacted`（recall 不低于基线） |
| 语言覆盖 | Vue 2.7 SFC + Java 8 至少各 5 个真实用例可解析 |
| 运行成本 | 全量构建 + 查询耗时、产物体积可接受（记录实测值） |
| 接入成本 | 能作为 provider 适配，不修改 `graph.json` 的 nodes/edges schema |

**任何一项不达标 → 不接入。** 记录负结果到 `benchmark/results/`，不要因为项目热门而引入。

## 如果达标：接在哪

现有接缝已经存在，不需要新架构：

- `shared/schemas/graph.schema.json` 的 `capabilities` 已预留 `symbol/call/reference/impact`；
- `runtime/contracts/graph-query.md` 已定义 provider 抽象；
- symbol 数据**不写入** `graph.json` 的 nodes/edges（节点类型白名单不含 `symbol`），
  而是作为 provider 查询结果返回。

接入形态建议：

```
graph.json (module/file, 现有，不变)
    +
Graphify provider (symbol/call/reference/impact, 独立产物)
    ↓
graph-query 协议按 capability 路由
```

**不做**：把 Graphify 的图与 `knowledge-index.json` 合并；把 Graphify 设为强制依赖；
修改 `graph.json` 的 SSOT；新增第二套知识图谱。

## 何时算 POC 完成

1. 真实 Graphify 在 Vue 2.7 SFC + Java 8 夹具上构建成功，产物可解析；
2. 用 `probe.mjs` 跑同一组真实用例，得到 suite vs Graphify 两组 `--json` 报告；
3. Graphify arm 报告落 `benchmark/results/graphify-poc.yaml`（**实测后才写**；baseline arm 已落
   `benchmark/results/graphify-poc-baseline.yaml`），并更新
   `mechanism-verification-ledger.md` 的 `graph-provider-symbol-intelligence` 行；
4. 按上方判定规则给出「接入 / 不接入」结论。

## 已跑：Graphify synthetic arm（2026-12-14）

- 工具：graphify **0.9.130**，装在临时 uv venv（`/tmp/graphify-poc-venv`，不是 Suite 依赖）
- 构建：`graphify update . --no-cluster` → 39 nodes / 52 edges
- cases：`cases.json`（10 条：callers / references / file-impact / symbol-impact）
- 结果：**9 pass / 1 partial / 0 fail / 0 unsupported**，mean recall **0.967**，precision **1.0**
- 记录：[benchmark/results/graphify-poc.yaml](../../results/graphify-poc.yaml)

唯一的 partial：

| Case | 现象 | 结论 |
|------|------|------|
| F4 | `src/utils/format.js` 的传递消费者 `OrderList` 没找到 | Vue 组件 import 未解析（`imports_from` 指向 `ref_components` 占位符）；文件→方法→调用者这条链是通的 |

J3 在 owner 归并后是 pass：Graphify 返回“类+方法”，按类归并后与期望一致，不是漏检。

Graphify 原生 CLI 交叉验证一致：`graphify callers formatPrice/findById` 与 `graphify affected` 的输出和探针一致。`rg` 交叉检查因本机未装 ripgrep 被跳过。

## 已跑：Graphify real-project arm（2026-12-14）

- 源码：东风畅行只读副本 `/tmp/graphify-real`（3 个 UI `src` + 4 个后端 `web-server/src/main/java`，2,753 文件复制的副本；**原始工作区未改**）
- 图：**15,999 nodes / 53,756 edges**（31 MB）；Vue **6,078** 节点，Java **7,054** 节点
- 解析：2,428 文件；6 个 Vue SFC 有语法错误被部分解析；201 个文件无符号（多为 `package-info.java`）
- cases：`cases.dongfeng-changxing.graphify.json`（7 条：3 callers + 1 symbol-impact + 3 file-impact）
- 结果：**7 pass / 0 partial / 0 fail / 0 unsupported**，recall **1.0**，precision **0.935**
- 记录：[benchmark/results/graphify-poc-real-project.yaml](../../results/graphify-poc-real-project.yaml)

已知限制：

- `@/axios`、`@/components/...` 这类 Vue 别名 import 未解析（生成 `ref_*` 占位符），54 个 `@/axios` 导入方无法作为文件级 impact 消费者；
- 6 个真实 Vue SFC 有语法错误（3 个 UI 的 `menu.vue` / `sub-menu.vue`）；
- S2 precision 0.67：返回了额外的同名类/方法调用者，recall 仍为 1.0。

**结论：Graphify 是一个可行的 symbol-intelligence provider（callers / references / symbol-impact），与模块级 `graph.json` 互补，不能替代它。** 接入时应走现有 graph provider 抽象，保留 `graph.json` 为 module SSOT，并接受/修复 Vue 别名 import 缺口；不要设为硬依赖。

## 已跑：baseline arm（2026-12-14）

- 项目：东风畅行 workspace（Vue 2.7 + Java 8）
- 图：`.project-knowledge/graph.json`（50 nodes / 101 edges）
- cases：`cases.dongfeng-changxing.json`
- 结果：**3/3 symbol 用例 unsupported，1/1 模块级 impact pass**（pass=1, unsupported=3, fail=0）
- 记录：[benchmark/results/graphify-poc-baseline.yaml](../../results/graphify-poc-baseline.yaml)

这证明现有图能回答模块级影响，但回答不了 symbol 级调用者；**不证明 Graphify 能回答**。

当前状态：**合成夹具 arm 9 pass / 1 partial；真实项目 arm 7/7 pass**。
ledger 记为「初步通过（synthetic + real-project cases）」；接入需另做 provider adapter 决策，
不在此 POC 中直接改核心。
