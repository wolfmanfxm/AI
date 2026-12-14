import test from 'node:test'
import assert from 'node:assert/strict'
import { formatPrice, addTax } from '../src/money.js'

test('formatPrice formats CNY', () => {
  assert.equal(formatPrice(12.5), '¥12.50')
})

test('formatPrice returns empty for null', () => {
  assert.equal(formatPrice(null), '')
})

test('addTax adds 6% by default', () => {
  assert.equal(addTax(100), 106)
})
