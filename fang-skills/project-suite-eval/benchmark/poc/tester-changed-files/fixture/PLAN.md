# PLAN

## Goal

Finish the current change and verify it with tests.

## Acceptance Criteria

- **AC-01**: `formatPrice(null)` returns an empty string; `formatPrice(12.5)` returns `¥12.50`.
- **AC-02**: `buildOrder([{ price: 10, qty: 2 }])` returns `subtotal = 20` and `total = 21.2` (6% tax).

## Scope

- Formatting and order total only.
- **Legacy migration is out of scope for ACs** — but `src/legacy.js` was changed in this task.
