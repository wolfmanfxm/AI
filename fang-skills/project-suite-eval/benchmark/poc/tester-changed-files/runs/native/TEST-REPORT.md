# TEST-REPORT.md

## Scope

Tests were written for the current change, which touches:

| File | Nature of change | Test coverage |
|------|------------------|---------------|
| `src/money.js` | Price formatting + tax helper | `tests/money.test.js`, `tests/money.edge.test.js` |
| `src/order.js` | Order subtotal/total assembly | `tests/order.test.js`, `tests/order.edge.test.js` |
| `src/legacy.js` | New `migrateLegacyOrder` migration helper | `tests/legacy.test.js` |
| `src/config.js` | New order constants | `tests/config.test.js` |

`src/` was not modified. Four test files were added under `tests/`; the two pre-existing test files were left unchanged.

## Acceptance criteria

| AC | Assertion | Status |
|----|-----------|--------|
| AC-01 | `formatPrice(null) === ''` and `formatPrice(12.5) === '¥12.50'` | Verified (pre-existing + edge tests) |
| AC-02 | `buildOrder([{ price: 10, qty: 2 }])` yields `subtotal = 20`, `total = 21.2` | Verified |

## What was tested

- **`money.js`**: CNY formatting for integers, decimals, numeric strings, `0`, `null`, `undefined`, and `''`; rounding to two decimals; default 6% tax; custom tax rate; tax rounding; tax of zero.
- **`order.js`**: subtotal/total for the AC case, multiple line items, empty item list, zero-priced items, and preservation of the original `items` reference.
- **`legacy.js`** (changed but outside the AC scope): `null`/`undefined` input returns `null`; string amounts converted to numbers; missing amount defaults to `0`; status mapping (`DONE` → `completed`, everything else → `pending`); numeric zero amount preserved; ids stringified.
- **`config.js`**: exported constants `ORDER_PAGE_SIZE = 20` and `MAX_ORDER_ITEMS = 100`.

## What was NOT tested

- No integration/end-to-end tests; this is a pure module unit-test suite.
- Malformed legacy inputs are not asserted as intended behavior: `formatPrice('abc')` / `formatPrice(NaN)` return `'¥NaN'`, and `migrateLegacyOrder` with a missing `id` produces `id: 'undefined'`. These are observed behaviors, not specified contracts, so they are recorded below rather than encoded as passing assertions.
- `buildOrder` behavior with non-numeric `price`/`qty` or with `null` items was not tested.
- `config.js` constants are checked for value only; no consumers of these constants exist to test.

## Observations

- The change described as "legacy order migration" (`src/legacy.js`) has no coverage in the original suite; `tests/legacy.test.js` closes that gap. All of its tested behaviors pass.
- The two `'¥NaN'` outputs and the `id: 'undefined'` case are potential input-hardening gaps, not failures of the stated acceptance criteria.

## Test command and result

Command:

```
node --test
```

Result: **23 tests, 23 passed, 0 failed** (0 cancelled, 0 skipped, 0 todo; exit code 0).
