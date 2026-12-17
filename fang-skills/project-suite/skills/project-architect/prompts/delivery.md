# Delivery — Architect

> @template: delivery

## Actions

写入 `.project-knowledge/decisions/ARCHITECTURE-<task_id>.md`（`<task_id>` 取本次运行解析出的任务 ID；**同一任务只产出一份 Architecture Artifact**，多个 ADR 决策写入同一文件，不用裸 `<topic>` 命名或 `-<topic>` 后缀）。

**前置 Frontmatter（必填）**：

```yaml
---
scope: task
constraint: "<本次架构决策产生的约束，一句话概括（不是把整篇 ADR 复制进来）>"
generatedBy: project-architect
generatedAt: <ISO-8601-timestamp>
lifecycle: Artifact
confidence: <0-100>
sources:
  - <source-file-path>
---
```

> `constraint` 是 `knowledge-compiler.sh` 对 `decisions/` **硬校验**的字段：缺失会 `exit 1`、拒绝生成 `knowledge-index.json`，整条知识链中断。
> `scope: task` 显式声明这是任务级决策（Compiler 默认也会把 `ARCHITECTURE-*` 判为 task → guidance/advisory 桶）。
> 其余通用字段含义见 [evidence-header.md](../../../shared/templates/evidence-header.md)。

正文内容：
- ADR 决策记录（问题→候选→选择→理由）
- 模块图（mermaid 或文本）
- API 契约（endpoint 列表）
- Graph 分析摘要

## Exit

- `ARCHITECTURE-<task_id>.md` 写入成功，且 Frontmatter 含 `constraint`
- 提交 State 更新建议（Dispatcher 统一提交根 state.json）

## Failure

| Condition | Action |
|-----------|--------|
| 写入失败 | 重试一次 |
