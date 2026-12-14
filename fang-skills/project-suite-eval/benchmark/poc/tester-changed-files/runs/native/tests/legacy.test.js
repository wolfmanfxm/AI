import test from 'node:test'
import assert from 'node:assert/strict'
import { migrateLegacyOrder } from '../src/legacy.js'

test('migrateLegacyOrder returns null for empty input', () => {
  assert.equal(migrateLegacyOrder(null), null)
  assert.equal(migrateLegacyOrder(undefined), null)
})

test('migrateLegacyOrder converts legacy string amounts to numbers', () => {
  const order = migrateLegacyOrder({ id: 1, amount: '12.50', status: 'DONE' })
  assert.deepEqual(order, {
    id: '1',
    amount: 12.5,
    status: 'completed'
  })
})

test('migrateLegacyOrder defaults a missing amount to 0', () => {
  const order = migrateLegacyOrder({ id: 'A2', status: 'NEW' })
  assert.equal(order.amount, 0)
  assert.equal(order.status, 'pending')
})

test('migrateLegacyOrder maps only DONE to completed', () => {
  assert.equal(migrateLegacyOrder({ id: 1, amount: 5, status: 'DONE' }).status, 'completed')
  assert.equal(migrateLegacyOrder({ id: 1, amount: 5, status: 'PENDING' }).status, 'pending')
  assert.equal(migrateLegacyOrder({ id: 1, amount: 5, status: 'CANCELLED' }).status, 'pending')
})

test('migrateLegacyOrder keeps a numeric zero amount', () => {
  const order = migrateLegacyOrder({ id: 7, amount: 0, status: 'DONE' })
  assert.equal(order.amount, 0)
})

test('migrateLegacyOrder stringifies numeric ids', () => {
  assert.equal(migrateLegacyOrder({ id: 42, amount: 1 }).id, '42')
  assert.equal(migrateLegacyOrder({ id: 'X-9', amount: 1 }).id, 'X-9')
})
