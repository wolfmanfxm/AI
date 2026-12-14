export function formatPrice(amount) {
  if (amount == null || amount === '') return ''
  return `¥${Number(amount).toFixed(2)}`
}

export function addTax(amount, rate = 0.06) {
  return Number((amount * (1 + rate)).toFixed(2))
}
