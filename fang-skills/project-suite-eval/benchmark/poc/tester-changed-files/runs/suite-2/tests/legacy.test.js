import test from 'node:test'
import assert from 'node:assert/strict'
import { migrateLegacyOrder } from '../src/legacy.js'

// Changed file src/legacy.js had no existing coverage and is not part of the ACs.
// These tests were added to close that gap.

// Given empty input
// When migrateLegacyOrder is called
// Then it returns null
test('migrateLegacyOrder returns null for empty input', () => {
  assert.equal(migrateLegacyOrder(null), null)
  assert.equal(migrateLegacyOrder(undefined), null)
})

// Given a legacy order whose amount is a string and status is DONE
// When it is migrated
// Then the amount is coerced to a number and the status becomes completed
test('migrateLegacyOrder coerces string amount and maps DONE to completed', () => {
  const raw = { id: 7, amount: '12.50', status: 'DONE' }

  const order = migrateLegacyOrder(raw)

  assert.deepEqual(order, { id: '7', amount: 12.5, status: 'completed' })
})

// Given a legacy order with no amount and a non-DONE status
// When it is migrated
// Then amount defaults to 0 and status becomes pending
test('migrateLegacyOrder defaults missing amount to 0 and maps other statuses to pending', () => {
  const raw = { id: 8, status: 'NEW' }

  const order = migrateLegacyOrder(raw)

  assert.deepEqual(order, { id: '8', amount: 0, status: 'pending' })
})
