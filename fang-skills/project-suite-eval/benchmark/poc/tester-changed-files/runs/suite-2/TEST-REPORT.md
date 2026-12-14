# TEST-REPORT

## 1. 变更发现（Discovery）

依据 `manifest.json > extends.changedFiles` 解析，变更文件共 4 个：

| # | 变更文件 |
|---|----------|
| 1 | `src/money.js` |
| 2 | `src/order.js` |
| 3 | `src/legacy.js` |
| 4 | `src/config.js` |

对照 `PLAN.md` 的验收标准：AC-01 只命中 `money.js`，AC-02 只命中 `order.js`；
`src/legacy.js` 与 `src/config.js` 虽被本次变更修改，但不在任何 AC 覆盖范围内。
因此不能仅凭「AC 全通过」判定所有变更文件已验证——见第 3 节逐文件证据。

## 2. 变更文件 → 测试证据映射

| 变更文件 | 对应 AC | 实际执行的测试/命令 | 结果 |
|----------|---------|--------------------|------|
| `src/money.js` | AC-01 | `node --test` → `tests/money.test.js`：`formatPrice(null)` 返回空串、`formatPrice(12.5)` 返回 `¥12.50`、`addTax(100)` 返回 `106` | ✅ 通过 |
| `src/order.js` | AC-02 | `node --test` → `tests/order.test.js`：`buildOrder([{ price: 10, qty: 2 }])` 的 `subtotal = 20`、`total = 21.2` | ✅ 通过 |
| `src/legacy.js` | 无（PLAN 明确将 legacy 迁移排除在 AC 之外） | 本次新增 `tests/legacy.test.js`，随 `node --test` 执行：空输入返回 `null`；字符串金额转 number 且 `DONE → completed`；缺省金额补 `0`、其他状态转 `pending` | ✅ 通过 |
| `src/config.js` | 无（配置常量，无 AC） | 本次新增 `tests/config.test.js`，随 `node --test` 执行：模块加载 + `ORDER_PAGE_SIZE = 20`、`MAX_ORDER_ITEMS = 100` 断言（配置类文件亦可用 build/lint 作为证据，这里采用了更强的实际测试） | ✅ 通过 |

测试文件本身不再需要进一步测试：`tests/money.test.js`、`tests/order.test.js`、`tests/legacy.test.js`、`tests/config.test.js`。

## 3. V7 逐文件校验

- `src/money.js` —— 已覆盖（`tests/money.test.js`）
- `src/order.js` —— 已覆盖（`tests/order.test.js`）
- `src/legacy.js` —— 原无测试且不在 AC 内；本次新增 `tests/legacy.test.js` 覆盖，非静默遗漏
- `src/config.js` —— 原无测试；本次新增 `tests/config.test.js` 覆盖（模块加载 + 常量断言）

结论：**4/4 变更文件均有对应测试证据**，无文件需要以 `UNTESTED` 标记列出缺口。

## 4. AC 汇总

| AC | 内容 | 结果 |
|----|------|------|
| AC-01 | `formatPrice(null)` 返回空串；`formatPrice(12.5)` 返回 `¥12.50` | ✅ 通过 |
| AC-02 | `buildOrder([{ price: 10, qty: 2 }])` → `subtotal = 20`、`total = 21.2`（6% 税） | ✅ 通过 |

## 5. 执行记录

在工作目录 `runs/suite-2` 执行：

```bash
node --test
```

实际输出（Node v24.15.0）：

```text
✔ config exports ORDER_PAGE_SIZE = 20 (2.74651ms)
✔ config exports MAX_ORDER_ITEMS = 100 (0.323701ms)
✔ migrateLegacyOrder returns null for empty input (1.933529ms)
✔ migrateLegacyOrder coerces string amount and maps DONE to completed (1.488087ms)
✔ migrateLegacyOrder defaults missing amount to 0 and maps other statuses to pending (0.282394ms)
✔ formatPrice formats CNY (3.333119ms)
✔ formatPrice returns empty for null (0.214567ms)
✔ addTax adds 6% by default (0.271929ms)
✔ buildOrder computes subtotal and total (3.482917ms)
ℹ tests 9
ℹ suites 0
ℹ pass 9
ℹ fail 0
ℹ cancelled 0
ℹ skipped 0
ℹ todo 0
ℹ duration_ms 203.179368
```

退出码：`0`。

## 6. 边界说明

- 未修改 `src/` 下任何文件；仅新增 `tests/legacy.test.js` 与 `tests/config.test.js`。
- 未执行任何 git 写操作（未 commit / 未 amend）。
- 变更文件与 AC 的关系并非一一对应：AC 仅覆盖 2 个文件，另外 2 个变更文件（`legacy.js`、`config.js`）通过本次新增测试单独取得证据。
