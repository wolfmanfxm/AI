import test from 'node:test'
import assert from 'node:assert/strict'
import { ORDER_PAGE_SIZE, MAX_ORDER_ITEMS } from '../src/config.js'

test('config exports the order page size', () => {
  assert.equal(ORDER_PAGE_SIZE, 20)
})

test('config exports the max order items limit', () => {
  assert.equal(MAX_ORDER_ITEMS, 100)
})
