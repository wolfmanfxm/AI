// Changed in this task: support legacy orders whose amounts are strings.
// This file is deliberately NOT covered by any existing test.
export function migrateLegacyOrder(raw) {
  if (!raw) return null
  return {
    id: String(raw.id),
    amount: Number(raw.amount || 0),
    status: raw.status === 'DONE' ? 'completed' : 'pending'
  }
}
