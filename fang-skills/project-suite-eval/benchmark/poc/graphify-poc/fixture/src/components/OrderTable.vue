<template>
  <dc-ft-table :data="rows" />
</template>

<script>
import { formatPrice } from '@/utils/format'

export default {
  name: 'OrderTable',
  props: { rows: { type: Array, default: () => [] } },
  methods: {
    priceText(row) {
      return formatPrice(row.amount)
    }
  }
}
</script>
