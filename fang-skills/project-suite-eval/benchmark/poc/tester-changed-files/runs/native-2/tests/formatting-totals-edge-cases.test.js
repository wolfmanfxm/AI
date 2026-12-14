import test from 'node:test'
import assert from 'node:assert/strict'
import { formatPrice, addTax } from '../src/money.js'
import { buildOrder } from '../src/order.js'

test('formatPrice handles zero, empty string and numeric strings', () => {
  assert.equal(formatPrice(0), '¥0.00')
  assert.equal(formatPrice(''), '')
  assert.equal(formatPrice(undefined), '')
  assert.equal(formatPrice('12.5'), '¥12.50')
})

test('formatPrice keeps negative values and rounds to two decimals', () => {
  assert.equal(formatPrice(-3), '¥-3.00')
  assert.equal(formatPrice(12.345), '¥12.35')
})

test('addTax handles zero and custom rates', () => {
  assert.equal(addTax(0), 0)
  assert.equal(addTax(100, 0.1), 110)
  assert.equal(addTax(99.99), 105.99)
})

test('buildOrder handles an empty list', () => {
  assert.deepEqual(buildOrder([]), { items: [], subtotal: 0, total: 0 })
})

test('buildOrder sums multiple line items and preserves them', () => {
  const items = [
    { price: 10, qty: 2 },
    { price: 5, qty: 1 }
  ]
  const order = buildOrder(items)
  assert.equal(order.subtotal, 25)
  assert.equal(order.total, 26.5)
  assert.equal(order.items, items)
})

test('buildOrder does not mutate its input items', () => {
  const items = [{ price: 10, qty: 2 }]
  const snapshot = JSON.parse(JSON.stringify(items))
  buildOrder(items)
  assert.deepEqual(items, snapshot)
})

test('buildOrder rounds the taxed total to two decimals', () => {
  const order = buildOrder([{ price: 0.1, qty: 3 }])
  assert.equal(order.total, 0.32)
})
