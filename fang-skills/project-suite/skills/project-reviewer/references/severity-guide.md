# Severity Guide — Reviewer

> 问题分级决策指南。给定一个发现，如何确定它属于哪一级。

## 决策树

```
发现一个问题 ↓

会导致生产事故（crash / 数据丢失 / 安全漏洞）？
  YES → 🔴 BLOCKER
  NO  ↓

大概率引发线上问题 / 造成严重技术债 / 使后续开发踩坑？
  YES → 🟠 HIGH
  NO  ↓

改善了会更好，但不改也不会出问题？
  YES → 🟡 MEDIUM
  NO  ↓

风格偏好 / 命名微调 / 不影响理解和运行？
  YES → 🟢 LOW（但如果不是明显改进，不提也行）
```

## 各轴严重度速查

| 发现类型 | 默认级别 | 升级条件 |
|---------|---------|---------|
| 未捕获的异步异常 | HIGH | 会导致数据丢失 → BLOCKER |
| `v-html` 渲染用户输入 | BLOCKER | - |
| console.log 打印 token | BLOCKER | - |
| 缺少 loading 状态 | MEDIUM | 会导致重复提交 → HIGH |
| 缺少空状态处理 | MEDIUM | - |
| 圈复杂度 > 15 | MEDIUM | > 25 → HIGH |
| 函数名 `data` / `list` 不够语义化 | LOW | 导致理解错误 → MEDIUM |
| 循环依赖 | HIGH | 导致构建失败 → BLOCKER |
| 重复代码 > 20 行 | MEDIUM | 3 处以上重复 → HIGH |
| N+1 查询 | HIGH | 列表 > 100 条 → BLOCKER |
| `import _ from 'lodash'` | MEDIUM | 包体积增加 > 100KB → HIGH |
| 事件监听未在 onUnmounted 清理 | MEDIUM | SPA 频繁进入离开 → HIGH |
| `as` 强制类型转换无校验 | MEDIUM | 会导致运行时错误 → HIGH |
| 新增/修改的判定逻辑（check/脚本/路径规则/provider 判断）无正反例测试 | HIGH | - |
| 新增业务分支逻辑无测试 | MEDIUM | 无法复现为 HIGH 风险路径 → HIGH |

## 证据要求（高严重度）

- **BLOCKER / HIGH 必须带直接复现证据**：可复跑的测试/命令 + 真实结果，或具体复现步骤（输入 → 期望 vs 实际）。格式见 [delivery.md](../prompts/delivery.md)。
- 无法复现（环境不可用 / 需线上数据 / 成本过高）时，**显式标 `UNVERIFIED` + 原因**，并在 Validation notes 列出；**不得把推测写成已确认缺陷**。
- 命令与结果必须是真实执行记录；未运行就写「未运行」，不得编造。
- 有 `UNVERIFIED` 的高严重度 finding 时，审查结论须列出它们，交由用户/QA 决定是否补充验证。

## 判定原则

1. **上下文加权**：同样的发现，在核心支付模块 vs 管理后台配置页，严重度可以差一级
2. **不问偏好**：if-else vs switch、`ref` vs `reactive`、`function` vs `=>` — 这些是风格偏好，不提
3. **不虚假报警**：标注 `[不确定]` 比错误分级好
4. **同类合并**：同一文件同一模式的多次出现合并为一条，标注多处 file:line
