import test from 'node:test'
import assert from 'node:assert/strict'
import { migrateLegacyOrder } from '../src/legacy.js'

test('migrateLegacyOrder returns null for empty input', () => {
  assert.equal(migrateLegacyOrder(null), null)
  assert.equal(migrateLegacyOrder(undefined), null)
})

test('migrateLegacyOrder coerces string amounts to numbers', () => {
  const migrated = migrateLegacyOrder({ id: 7, amount: '19.99', status: 'DONE' })
  assert.deepEqual(migrated, {
    id: '7',
    amount: 19.99,
    status: 'completed'
  })
  assert.equal(typeof migrated.amount, 'number')
})

test('migrateLegacyOrder maps only DONE to completed', () => {
  assert.equal(migrateLegacyOrder({ id: 1, amount: '1', status: 'DONE' }).status, 'completed')
  assert.equal(migrateLegacyOrder({ id: 1, amount: '1', status: 'PENDING' }).status, 'pending')
  assert.equal(migrateLegacyOrder({ id: 1, amount: '1', status: 'CANCELLED' }).status, 'pending')
  assert.equal(migrateLegacyOrder({ id: 1, amount: '1' }).status, 'pending')
})

test('migrateLegacyOrder defaults a missing amount to 0', () => {
  assert.equal(migrateLegacyOrder({ id: 1 }).amount, 0)
  assert.equal(migrateLegacyOrder({ id: 1, amount: '' }).amount, 0)
  assert.equal(migrateLegacyOrder({ id: 1, amount: '0' }).amount, 0)
})

test('migrateLegacyOrder keeps string ids as-is', () => {
  assert.equal(migrateLegacyOrder({ id: 'abc-1', amount: '5.5', status: 'DONE' }).id, 'abc-1')
})

test('migrateLegacyOrder does not mutate the raw input', () => {
  const raw = { id: 9, amount: '3.25', status: 'DONE', extra: 'ignored' }
  const snapshot = { ...raw }
  const migrated = migrateLegacyOrder(raw)
  assert.deepEqual(raw, snapshot)
  assert.deepEqual(Object.keys(migrated).sort(), ['amount', 'id', 'status'])
  assert.equal(migrated.extra, undefined)
})
