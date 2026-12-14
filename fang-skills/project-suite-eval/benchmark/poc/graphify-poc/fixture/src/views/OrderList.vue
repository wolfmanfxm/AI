<template>
  <div>
    <order-table :rows="rows" />
    <order-dialog :visible="dialogVisible" :form="form" />
  </div>
</template>

<script>
import OrderTable from '@/components/OrderTable.vue'
import OrderDialog from '@/components/OrderDialog.vue'
import { getOrderList } from '@/api/order'

export default {
  name: 'OrderList',
  components: { OrderTable, OrderDialog },
  data() {
    return { rows: [], dialogVisible: false, form: {} }
  },
  methods: {
    load() {
      return getOrderList({ pageIndex: 1, pageSize: 20 }).then((res) => {
        this.rows = res.rows || []
      })
    }
  }
}
</script>
