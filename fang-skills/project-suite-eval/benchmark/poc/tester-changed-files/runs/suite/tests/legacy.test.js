import test from 'node:test'
import assert from 'node:assert/strict'
import { migrateLegacyOrder } from '../src/legacy.js'

// Given a missing legacy order
// When migrating
// Then the result is null
test('migrateLegacyOrder returns null for null/undefined input', () => {
  assert.equal(migrateLegacyOrder(null), null)
  assert.equal(migrateLegacyOrder(undefined), null)
})

// Given a legacy order whose amount is a string
// When migrating
// Then id and amount are normalized to a string and a number
test('migrateLegacyOrder normalizes id and string amount', () => {
  const migrated = migrateLegacyOrder({ id: 42, amount: '19.90', status: 'DONE' })
  assert.equal(migrated.id, '42')
  assert.equal(migrated.amount, 19.9)
})

// Given a legacy order with a non-DONE status
// When migrating
// Then status becomes pending and a missing amount defaults to 0
test('migrateLegacyOrder maps status and defaults missing amount', () => {
  const migrated = migrateLegacyOrder({ id: 'A1', status: 'NEW' })
  assert.equal(migrated.amount, 0)
  assert.equal(migrated.status, 'pending')
})

// Given a DONE legacy order
// When migrating
// Then status becomes completed
test('migrateLegacyOrder maps DONE to completed', () => {
  assert.equal(migrateLegacyOrder({ id: 1, amount: 5, status: 'DONE' }).status, 'completed')
})
