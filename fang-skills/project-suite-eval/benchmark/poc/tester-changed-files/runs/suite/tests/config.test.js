import test from 'node:test'
import assert from 'node:assert/strict'
import * as config from '../src/config.js'

// Given the config module
// When imported
// Then the order constants are exposed with the expected values
test('config exports order constants', () => {
  assert.equal(config.ORDER_PAGE_SIZE, 20)
  assert.equal(config.MAX_ORDER_ITEMS, 100)
})

// Given the config module
// When imported
// Then the exported constants are numbers
test('config constants are numeric', () => {
  assert.equal(typeof config.ORDER_PAGE_SIZE, 'number')
  assert.equal(typeof config.MAX_ORDER_ITEMS, 'number')
})
