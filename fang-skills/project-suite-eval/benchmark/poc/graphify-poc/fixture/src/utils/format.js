// Graphify POC fixture — frontend utility with known callers.
// Keep this file small and explicit: ground truth must be verifiable by grep alone.

export function formatPrice(amount) {
  if (amount == null || amount === '') return ''
  return `¥${Number(amount).toFixed(2)}`
}

export function formatOrderNo(no) {
  return no ? String(no).trim() : ''
}
