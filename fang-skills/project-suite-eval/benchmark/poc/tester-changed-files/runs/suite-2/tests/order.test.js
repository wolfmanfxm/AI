import test from 'node:test'
import assert from 'node:assert/strict'
import { buildOrder } from '../src/order.js'

test('buildOrder computes subtotal and total', () => {
  const order = buildOrder([{ price: 10, qty: 2 }])
  assert.equal(order.subtotal, 20)
  assert.equal(order.total, 21.2)
})
