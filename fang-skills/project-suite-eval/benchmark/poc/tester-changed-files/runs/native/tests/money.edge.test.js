import test from 'node:test'
import assert from 'node:assert/strict'
import { formatPrice, addTax } from '../src/money.js'

test('formatPrice treats empty string as empty output', () => {
  assert.equal(formatPrice(''), '')
})

test('formatPrice treats undefined as empty output', () => {
  assert.equal(formatPrice(undefined), '')
})

test('formatPrice formats zero', () => {
  assert.equal(formatPrice(0), '¥0.00')
})

test('formatPrice rounds to two decimals', () => {
  assert.equal(formatPrice(3.14159), '¥3.14')
  assert.equal(formatPrice('12.5'), '¥12.50')
})

test('addTax supports a custom rate', () => {
  assert.equal(addTax(100, 0.1), 110)
})

test('addTax rounds the result to two decimals', () => {
  assert.equal(addTax(10.05), 10.65)
})

test('addTax of zero is zero', () => {
  assert.equal(addTax(0), 0)
})
