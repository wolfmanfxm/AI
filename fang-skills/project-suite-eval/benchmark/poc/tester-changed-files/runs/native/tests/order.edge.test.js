import test from 'node:test'
import assert from 'node:assert/strict'
import { buildOrder } from '../src/order.js'

test('buildOrder handles an empty item list', () => {
  assert.deepEqual(buildOrder([]), { items: [], subtotal: 0, total: 0 })
})

test('buildOrder sums multiple line items', () => {
  const order = buildOrder([
    { price: 10, qty: 2 },
    { price: 5, qty: 1 }
  ])
  assert.equal(order.subtotal, 25)
  assert.equal(order.total, 26.5)
})

test('buildOrder keeps the original items', () => {
  const items = [{ price: 10, qty: 2 }]
  assert.equal(buildOrder(items).items, items)
})

test('buildOrder handles zero-priced items', () => {
  const order = buildOrder([{ price: 0, qty: 5 }])
  assert.equal(order.subtotal, 0)
  assert.equal(order.total, 0)
})
