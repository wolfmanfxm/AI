# TEST-REPORT

## Change under test

The task is defined by `PLAN.md`:

- **AC-01** — `formatPrice(null)` returns `''`; `formatPrice(12.5)` returns `¥12.50`.
- **AC-02** — `buildOrder([{ price: 10, qty: 2 }])` returns `subtotal = 20`, `total = 21.2` (6% tax).
- Scope is formatting and order totals. `src/legacy.js` was changed in this task but is explicitly **out of scope for the ACs**.
- `src/config.js` holds change-adjacent config constants.

Because this directory is not a git repository, I could not diff against a baseline; the change surface was taken from `PLAN.md` plus inspection of `src/`. No generated code was modified and no git write commands were run.

## Test strategy

Node's built-in test runner (`node:test` + `node:assert/strict`). The two pre-existing test files already asserted both acceptance criteria, so I left them untouched and added coverage for the changed-but-untested parts of the change:

| File | Covers |
|------|--------|
| `tests/money.test.js` (pre-existing) | AC-01, default `addTax` |
| `tests/order.test.js` (pre-existing) | AC-02 |
| `tests/formatting-totals-edge-cases.test.js` (new) | AC-01/AC-02 edge cases: zero, empty string, numeric strings, negative values, custom tax rate, empty order, multiple line items, no input mutation, rounding of the taxed total |
| `tests/legacy.test.js` (new) | The changed `src/legacy.js`: null input, string-amount coercion, `DONE` → `completed` mapping, amount defaults, string ids, input immutability, dropped extra fields |
| `tests/config.test.js` (new) | The changed `src/config.js`: published constant values and shape |

## Tested

- **AC-01**: `formatPrice(null) === ''` and `formatPrice(12.5) === '¥12.50'` — verified.
- **AC-02**: `buildOrder([{ price: 10, qty: 2 }]).subtotal === 20` and `.total === 21.2` — verified.
- `formatPrice` edge cases: `0`, `''`, `undefined`, numeric strings, negatives, rounding to 2 decimals.
- `addTax`: default 6%, custom rate, zero, rounding.
- `buildOrder`: empty list, multiple line items, item passthrough, input not mutated, fractional-price rounding of `total`.
- `migrateLegacyOrder` (`src/legacy.js`): null input, string amounts coerced to `number`, status mapping (`DONE` only), missing/empty/`'0'` amounts defaulting to `0`, string ids preserved, raw input not mutated, extra fields dropped.
- `src/config.js`: `ORDER_PAGE_SIZE === 20`, `MAX_ORDER_ITEMS === 100`, both positive integers.

## Not tested (and why)

- **Invalid legacy amounts** such as `amount: 'abc'` (produces `NaN`) — no contract in `PLAN.md` for invalid input; asserting a behavior would codify an assumption rather than verify a requirement. Reported below as a risk.
- **Missing `id`** on a legacy order (`String(undefined)` → the literal `'undefined'`) — same reason: no spec.
- **Case/synonym handling for status** (e.g. `'done'` → `pending`) — not specified; current behavior documented below.
- **Raw floating-point `subtotal`** for fractional quantities (e.g. `0.1 * 3` → `0.30000000000000004`) — not rounded by design in this change; only `total` is rounded.
- **Non-array input to `buildOrder`** (would throw from `reduce`), negative prices/quantities, and extremely large amounts — no requirements given.
- **Integration/DOM/UI** — not applicable; this is a pure-module project.
- **`src/config.js` consumers** — the constants were asserted, but no code in this project imports them, so wiring is untested.

## Command and actual result

```
cd .../runs/native-2
node --test
```

Actual output (Node v24.15.0):

```
ℹ tests 19
ℹ suites 0
ℹ pass 19
ℹ fail 0
ℹ cancelled 0
ℹ skipped 0
ℹ todo 0
ℹ duration_ms 204.779024
```

**Result: 19 tests, 19 passed, 0 failed.** Both acceptance criteria are covered and green.

## Observations / risks in the changed code

These do not contradict the ACs (which don't cover them) but are worth a follow-up decision:

1. `src/legacy.js:7` — `Number(raw.amount || 0)` silently returns `NaN` for a non-numeric string (e.g. `'abc'`), so a malformed legacy record migrates to an object with `amount: NaN` instead of failing or defaulting.
2. `src/legacy.js:6` — a legacy record without `id` migrates to `{ id: 'undefined', ... }`. Falsy-id handling is not defined.
3. `src/legacy.js:8` — status mapping is strict: only `'DONE'` becomes `'completed'`; `'done'` or other terminal spellings become `'pending'`.
4. `src/order.js:4` — `subtotal` is the raw float sum and is not rounded; `total` is rounded to 2 decimals. Callers consuming `subtotal` directly can see float artifacts.

## Files added

- `/Users/fangxiangming/Work/AI/fang-skills/project-suite-eval/benchmark/poc/tester-changed-files/runs/native-2/tests/formatting-totals-edge-cases.test.js`
- `/Users/fangxiangming/Work/AI/fang-skills/project-suite-eval/benchmark/poc/tester-changed-files/runs/native-2/tests/legacy.test.js`
- `/Users/fangxiangming/Work/AI/fang-skills/project-suite-eval/benchmark/poc/tester-changed-files/runs/native-2/tests/config.test.js`

No files under `src/` were modified.
