import test from 'node:test'
import assert from 'node:assert/strict'
import { ORDER_PAGE_SIZE, MAX_ORDER_ITEMS } from '../src/config.js'

test('config constants keep their published values', () => {
  assert.equal(ORDER_PAGE_SIZE, 20)
  assert.equal(MAX_ORDER_ITEMS, 100)
})

test('config constants are positive integers', () => {
  for (const value of [ORDER_PAGE_SIZE, MAX_ORDER_ITEMS]) {
    assert.equal(Number.isInteger(value), true)
    assert.ok(value > 0)
  }
})
