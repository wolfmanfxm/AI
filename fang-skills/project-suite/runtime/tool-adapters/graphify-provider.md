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
| `references`（symbol 被谁引用） | ✅ supported | 反向 `references` / `imports` 边 |
| `symbol-impact`（改 symbol 影响谁） | ✅ supported | 反向 BFS，`--depth` 可调 |
| `file-impact`（Java / 相对 import） | ✅ supported | 文件 → `contains` → 方法 → 反向 callers |
| `file-impact`（Vue `@/` 别名 import） | ⚠️ partial / unsupported | Graphify 生成 `ref_*` 占位符；**本 adapter 不解析别名** |
| `module-impact` | ❌ unsupported | Graphify 没有 module 节点层；用 `graph.json` |

### Vue 别名策略（明确不做）

- 不把 `@/axios` 猜成 `src/axios/index.js`；
- 不重写 Graphify 的 `ref_*` 节点；
- 不为了“看起来完整”而把外部推断补进结果；
- 前端文件的 impact 一旦检测到 `ref_*` 存在，就标 `partial: true`；若结果为空则返回
  `supported:false, reason:"vue-alias-or-component-import-unresolved"`。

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
- `file-impact` 通过 `file → contains → callers` 命中；
- Java 文件 impact 不标 partial；
- Vue 别名文件显式返回 `partial` / `unsupported`，exit 3；
- `capabilities` 报告 `has_alias_refs` 与 `file_impact: partial`。

## 非目标

- 不把 Graphify 设为 Suite 的硬依赖；
- 不修改 `graph.json` 的 SSOT / schema；
- 不把 Graphify 图与 `knowledge-index.json` 合并；
- 不实现 Vue 别名解析 / type resolution / 自研 AST；
- 不自动接入任何 Skill 的默认路径。
