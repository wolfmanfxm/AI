<template>
  <dc-dialog :visible="visible" title="订单编辑">
    <dc-form-item label="金额">{{ priceText(form) }}</dc-form-item>
  </dc-dialog>
</template>

<script>
import { saveOrder } from '@/api/order'
import { formatPrice } from '@/utils/format'

export default {
  name: 'OrderDialog',
  props: { visible: Boolean, form: { type: Object, default: () => ({}) } },
  methods: {
    priceText(form) {
      return formatPrice(form.amount)
    },
    submit(form) {
      return saveOrder(form)
    }
  }
}
</script>
