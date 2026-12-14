import test from 'node:test'
import assert from 'node:assert/strict'
import { ORDER_PAGE_SIZE, MAX_ORDER_ITEMS } from '../src/config.js'

// Changed file src/config.js is config-only (no AC). This test verifies the
// module loads and exposes the expected constants.

test('config exports ORDER_PAGE_SIZE = 20', () => {
  assert.equal(ORDER_PAGE_SIZE, 20)
})

test('config exports MAX_ORDER_ITEMS = 100', () => {
  assert.equal(MAX_ORDER_ITEMS, 100)
})
