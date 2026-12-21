# Adapter Protocol v1.0

> Skill 如何通过 Adapter 调用工具的标准协议。

## 原则

1. **Skill 不直接调用 MCP Tool** — 通过 Adapter
2. **Skill 不直接写 Bash 命令** — 通过 Adapter（简单的读操作除外）
3. **替换 Provider 不影响 Skill** — 改 adapter-registry.yaml 即可

## 调用格式

Skill 在 prompts/ 中使用以下格式声明工具调用：

```
@adapter:<domain>.<operation> [args]
```

Host 解析 → 查 adapter-registry.yaml → 找 provider → 执行。

## 示例

```
# Skill prompts/ 中:
@adapter:filesystem.search "<统一表格>" "src/views/"
  → Host: Bash("grep -r '<统一表格>' src/views/")

@adapter:browser.navigate "http://localhost:3000"
  → Host: mcp__playwright__browser_navigate("http://localhost:3000")

@adapter:git.diff
  → Host: Bash("git diff")

# Provider 不可用时自动降级:
@adapter:filesystem.search → mcp__filesystem 不可用 → fallback: Bash(grep)
```

## Provider 降级

 Host 按 adapter-registry.yaml 的 `providers` 顺序尝试：
1. primary → 可用则使用
2. fallback → primary 不可用时降级

## 新增 Adapter

1. 在 `adapter-registry.yaml` 注册新 domain
2. 定义 operations + providers
3. Skill 立即可用 `@adapter:<domain>.<operation>`

## 直接调用 → Adapter 映射

| 直接调用 | Adapter 等价调用 | 涉及 Skill |
|---------|-----------------|-----------|
| `Read("path")` | `@adapter:filesystem.read path` | all |
| `Write("path", content)` | `@adapter:filesystem.write path` | generator, documenter |
| `Bash("grep ...")` | `@adapter:filesystem.search pattern path` | analyzer, reviewer |
| `Bash("find ...")` | `@adapter:filesystem.find pattern` | analyzer |
| `Bash("ls ...")` | `@adapter:filesystem.list path` | analyzer |
| `Bash("git log/diff/status")` | `@adapter:git.log / diff / status` | releaser, reviewer |
| `WebFetch(url)` | `@adapter:network.fetch url` | architect |
| `WebSearch(query)` | `@adapter:network.search query` | architect |
| `mcp__playwright__*` | `@adapter:browser.*` | tester (E2E) |
| `mcp__figma__*` | `@adapter:design.*` | generator (design→code) |

## 迁移优先级

只迁移 I/O 操作（filesystem/git/network/browser/design），**不迁移 Prompt/Thinking**。

| 优先级 | Skill | 直接调用数 | 迁移收益 |
|--------|-------|----------|---------|
| P0 | **analyzer** (discovery.md) | ~8 Read/Bash | 高 — 跨 runtime 最频繁 |
| P1 | **generator** (execution.md) | ~5 Read/Write | 高 — 代码生成核心 |
| P2 | **releaser** (execution.md) | ~3 Bash(git) | 中 — git 操作跨平台差异大 |
| P3 | 其余 Skill | ~22 | 低 — 逐步迁移 |

## 新增 Provider

1. 在 domain 的 `providers` 加新条目
2. 现有 Skill 自动获得新 provider（无需修改）

## Capability Seam 验收（Contract + Provider + Consumer + Integration Test）

一个 adapter capability 只有**同时**具备以下四项才算「已接入的正式能力」——**四项缺一不可**：

| 要素 | 含义 | 证据位置 |
|------|------|---------|
| **Contract** | registry 声明 operation + 输出契约（supported / partial / reason / limitations 等） | `adapter-registry.yaml` + 对应 provider 契约文档 |
| **Provider** | 实际可调用的实现（primary / fallback / optional） | 脚本或 MCP Tool；未配置时显式 `supported:false` |
| **Consumer** | 至少一个 Skill 在 prompt / workflow 中**真实调用**该 operation | `skills/*/prompts/*.md` 中的 `@adapter:<domain>.<operation>` |
| **Integration Test** | 端到端验证「Consumer 经 Provider 拿到有效结果」的自检（不只是 Provider 单测） | `shared/scripts/check-*.sh`（如 `check-graphify-provider.sh`） |

- 只有 Contract + Provider（+ Provider 自检）而**没有 Consumer** 的，只能标 `Optional` / `Experimental`（POC），
  **不得**计入「已接入的正式能力」，也不要求其他 Skill 为了「看起来完整」强行接入。
- 只有 Consumer 声明而缺 Provider 或 Integration Test 的，属于声明型假能力，应移除声明或补齐实现。
- 从 POC 升级为正式能力：先补一个真实 Consumer 与对比验证（证明它发现了现有能力遗漏的结果），
  再改 registry 状态为正式并补 Integration Test。

**当前判定 — Graphify**：Contract ✅（`graph` domain 的 `symbol_callers` / `symbol_references` / `symbol_impact`）、
Provider ✅（`graphify-provider.mjs`）、Provider 自检 ✅（`check-graphify-provider.sh`）、
**Consumer ❌**（没有 Skill 调用 `@adapter:graph.symbol_*`）→ 保持 `optional: graphify`；
等真正的 Reviewer Consumer + Integration Test 后再评估正式接入。

## 验证

`shared/scripts/check-drift.sh` 做机器可判的部分：

- **Drift 6（引用解析）**：所有 `@adapter:<domain>.<operation>` 引用必须解析到 registry 中真实存在的 domain **和 operation**；未注册 → DRIFT（exit 1）。
- **Drift 7（Seam 验收）**：按本表逐 operation 判定 Consumer 维度——
  - 有 `@adapter:` 消费 → 计入「正式已消费」；
  - `optional: true` 且无消费 → 判 `Optional/POC`，不计入正式能力（不报错）；
  - 非 optional 且无消费 → ⚠️「声明未消费」（WARN）：补 Consumer 或标 optional 后才算正式能力。
- **Integration Test 不由脚本判定**（无法静态证明 Consumer 经 Provider 拿到有效结果）：由端到端自检/eval 提供证据，脚本不打印无依据的 ✅。
- 自检：`shared/scripts/check-drift-selftest.sh`（正向 fixture + operation 级错误引用 + registry 不可解析三例，证明检查器双向有判别力）。
