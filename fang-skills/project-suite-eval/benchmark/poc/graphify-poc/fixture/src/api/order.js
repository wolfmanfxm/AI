// Graphify POC fixture — API module with known consumers.
import { request } from '@/axios'

export function getOrderList(params) {
  return request({ url: '/api/opr/web/order/listPage', method: 'post', data: params })
}

export function saveOrder(data) {
  return request({ url: '/api/opr/web/order/save', method: 'post', data })
}
