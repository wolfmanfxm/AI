import { addTax } from './money.js'

export function buildOrder(items) {
  const subtotal = items.reduce((sum, item) => sum + item.price * item.qty, 0)
  return { items, subtotal, total: addTax(subtotal) }
}
