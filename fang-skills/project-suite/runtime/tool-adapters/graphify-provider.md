# Graphify Provider Adapter v0.1 — optional, read-only

> 状态：**Optional / Read-only / Experimental**。不是 Suite 的默认依赖，不被任何 Skill 自动调用。
> 证据：`project-suite-eval` 的 `graphify-poc` / `graphify-poc-real-project`（Graphify 0.9.130）。

## 定位

`runtime/contracts/graph-query.md` 把图能力分成两层：

| 层 | 提供者 | 产物 |
|----|--------|------|
| module / file | `project-analyzer` | `.project-knowledge/graph.json`（**module SSOT，不变**） |
| symbol / call / reference / impact | 外部 provider | 本 adapter 读取 Graphify 的 `graphify-out/graph.json` |

本 adapter **只读** Graphify 的图，按 capability 回答 symbol 级问题。它：

- ✅ 独立：一个 Node 脚本，不 import Suite 的任何 skill
- ✅ 可选：没装 Graphify / 没有图时，返回 `supported:false`，不阻断 module 查询
- ✅ 只读：不写 graph.json、不改项目、不做增量索引
- ❌ 不替代 `graph.json`：module/file 级查询仍走 analyzer 的图
- ❌ 不自行解析 Vue 别名：`@/...` 产生的 `ref_*` 占位符显式标 `partial` / `unsupported`

## CLI

```bash
node shared/scripts/graphify-provider.mjs capabilities --graph <graph.json> [--pretty]
node shared/scripts/graphify-provider.mjs callers      --graph <graph.json> --symbol <name> [--pretty]
node shared/scripts/graphify-provider.mjs references   --graph <graph.json> --symbol <name> [--pretty]
node shared/scripts/graphify-provider.mjs impact       --graph <graph.json> --target <file-or-symbol> [--depth N] [--pretty]
```

退出码：

| 码 | 含义 |
|----|------|
| 0 | supported（包括 `partial: true`） |
| 3 | unsupported，且给出 `reason`（**不返回静默空结果**） |
| 64 | 用法错误 |
| 65 | 图读取/解析失败 |

## 输出契约

```json
{
  "provider": "graphify",
  "readOnly": true,
  "optional": true,
  "graph": "<path>",
  "capability": "callers | references | impact | symbol-impact | capabilities",
  "query": { "symbol": "formatPrice" },
  "supported": true,
  "partial": false,
  "results": [
    {
      "label": "priceText()",
      "owner": "OrderTable",
      "file": "src/components/OrderTable.vue",
      "line": "L12",
      "relation": "calls",
      "confidence": "INFERRED"
    }
  ],
  "limitations": []
}
```

- `owner`：把 method label 归并到所属类/文件（`OrderTable.priceText()` → `OrderTable`），便于模块级消费。
- `partial`：结果可用，但已知不完整。
- `limitations[]`：机器可读的原因，当前只有
  `vue-alias-or-component-import-unresolved`。
- `supported:false` 时必有 `reason`，且 `results` 为空——**不允许用空数组假装成功**。
- `supported:false` 表示**当前查询无法提供可信的完整结果**（例如空结果 + 图级 unresolved alias 限制），
  **不等于** Graphify 未实现该 capability；能力是否受支持以「能力矩阵」为准。

`capabilities` 命令的 `supported` 仍是布尔值（adapter 可用），能力矩阵在 `capabilities` 字段：

```json
{
  "capability": "capabilities",
  "supported": true,
  "capabilities": {
    "supported": { "callers": true, "references": true, "symbol_impact": true },
    "partial":   { "file_impact": true },
    "unsupported": { "module_impact": "Graphify has no module-node layer; use graph.json" }
  },
  "graph_info": { "nodes": 39, "edges": 52, "has_alias_refs": true }
}
```

## 能力矩阵

| 能力 | 状态 | 说明 |
|------|------|------|
| `callers`（谁调用 symbol） | ✅ supported | 反向 `calls` / `indirect_call` 边 |
| `references`（symbol 被谁引用） | ✅ supported | 反向 `references` / `imports_from` 边（兼容 `imports`）；**不含** `calls` / `indirect_call` |
| `symbol-impact`（改 symbol 影响谁） | ✅ supported | 反向 BFS，`--depth` 可调 |
| `file-impact`（Java / 相对 import） | ✅ supported | 文件 → `contains` → 方法 → 反向 callers |
| `file-impact`（Vue `@/` 别名 import） | ⚠️ partial / unsupported | Graphify 生成 `ref_*` 占位符；**本 adapter 不解析别名** |
| `module-impact` | ❌ unsupported | Graphify 没有 module 节点层；用 `graph.json` |

**关系判定（正向白名单，以真实 0.9.130 输出为准）**：
- `callers`：`calls` / `indirect_call`
- `references`：`references` / `imports_from`（兼容 `imports`）
- `impact`：以上两类并集（`calls` / `indirect_call` / `references` / `imports_from`）
- 空 relation 或未知 relation **不参与**确定性调用 / 引用 / 影响链判断。

### Vue 别名策略（明确不做）

- 不把 `@/axios` 猜成 `src/axios/index.js`；
- 不重写 Graphify 的 `ref_*` 节点；
- 不为了“看起来完整”而把外部推断补进结果；
- 前端文件的 impact 在图级存在 `ref_*` 时采用保守降级：标 `partial: true`；若结果为空则返回
  `supported:false, reason:"vue-alias-or-component-import-unresolved"`。这是**图级完整性限制**，
  不是对每个前端文件别名依赖的断言（见下节）。

### Frontend Impact Completeness（图级限制）

当 Graphify 图中存在未解析的 `ref_*` 占位符时，前端 Impact 查询统一采用保守降级，标 `partial: true`（空结果时 `supported:false`）。

**原因**：
- Graphify 输出不保留足以把每个占位符关联回原始 import 路径 / 目标文件的来源信息；
- 没有 Vue Alias Resolver 时，adapter 无法判断某个未解析引用是否影响当前查询文件。

**范围**：
- 这是**图级**完整性限制，不表示每个前端文件都直接依赖未解析别名；
- 机器字段 `limitations[].scope = "file-impact"` 表示「**file-impact 这项能力**受上述图级限制影响」，
  不是已定位到某个文件的缺陷——不要在消费端把它解读为单文件问题；能力级 `supported` / `partial`
  仍由具体查询结果决定（见能力矩阵）；
- 不能仅因为「当前查询没有命中具体的未解析引用」就把结果降级为完整——在缺少目标级归属证据时，保守标记必须保留。

**空结果**：
- 在该限制下，空结果（`supported:false`）**不得**被解读为「不存在影响」的证据；
  `unsupported` 表示当前查询无法提供可信的完整结果，而非 Graphify 未实现 Impact 能力。

**重新评估为查询级判定的条件**（仅在出现以下任一条件时）：
1. Graphify 输出能够追踪 `ref_*` 对应的原始 import 文件与路径；
2. adapter 获得可靠的查询级 unresolved-reference 证据；
3. 新的真实项目 fixture 证明全局降级产生大量可识别的无关误报。

在此之前：不开发 Vue Alias Resolver、不修改 `graph.json`、不扩大 adapter 职责。

## 与 graph-query 协议的关系

Skill 仍按 capability 查询，不关心 provider：

```text
@adapter:graph.symbol_callers --graph <graphify-out/graph.json> --symbol formatPrice
@adapter:graph.symbol_references --graph <graphify-out/graph.json> --symbol formatPrice
@adapter:graph.symbol_impact --graph <graphify-out/graph.json> --target formatPrice --depth 2
```

`runtime/tool-adapters/adapter-registry.yaml` 的 `graph` domain 把本 adapter 标为 `optional`。
**当前没有任何 Skill 自动加载它**——是否接线由使用者显式调用，或由未来的 provider adapter 决策决定。

## 自我验证

```bash
bash shared/scripts/check-graphify-provider.sh
```

自检覆盖：

- `callers` / `references` 在 resolved 边上命中；
- 负向：`calls` / `indirect_call` 边不会作为 `references` 返回；空 relation / 未知 relation 不参与确定性调用链判断；
- 真实 Graphify 0.9.130 输出 fixture（`shared/scripts/graphify-provider.graphify-0.9.130.json`，脱敏）上的关系行为；
- `file-impact` 通过 `file → contains → callers` 命中；
- Java 文件 impact 不标 partial；
- Vue 别名文件显式返回 `partial` / `unsupported`，exit 3；
- `capabilities` 报告 `has_alias_refs` 与 `file_impact: partial`，且不声明未实现的 `symbol_search` / `symbol_definition`。

## 非目标

- 不把 Graphify 设为 Suite 的硬依赖；
- 不修改 `graph.json` 的 SSOT / schema；
- 不把 Graphify 图与 `knowledge-index.json` 合并；
- 不实现 Vue 别名解析 / type resolution / 自研 AST；
- 不自动接入任何 Skill 的默认路径。
