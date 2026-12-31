<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import ListTable from 'dashboard/components-next/compact-table/ListTable.vue';
import AccountingAmount from 'dashboard/components-next/compact-table/AccountingAmount.vue';
import { formatSaleAmount } from 'dashboard/helper/saleAmount';
import { formatBillingDate } from '../billingDate';

const props = defineProps({
  payments: { type: Array, default: () => [] },
});

const { t, locale } = useI18n();
const statusLabel = payment =>
  // eslint-disable-next-line @intlify/vue-i18n/no-dynamic-keys
  t(`PAYPHONE.STATES.${payment.status}`);
const amountText = payment =>
  formatSaleAmount(payment.amount / 100, payment.currency, locale.value).text;

const rows = computed(() => props.payments);
const statusOptions = computed(() =>
  [...new Set(props.payments.map(payment => payment.status))].map(value => ({
    value,
    label: statusLabel({ status: value }),
  }))
);

const columns = computed(() => [
  {
    key: 'created_at',
    label: t('PAYPHONE.HISTORY_TABLE.DATE'),
    sortKey: 'created_at',
    priority: 'essential',
    minWidth: 10,
    name: true,
    value: payment => formatBillingDate(payment.created_at, locale.value),
    sortValue: payment => new Date(payment.created_at).getTime(),
  },
  {
    key: 'plan',
    label: t('PAYPHONE.HISTORY_TABLE.PLAN'),
    sortKey: 'plan',
    priority: 'essential',
    minWidth: 10,
    maxWidth: 16,
    subtitle: true,
    value: payment => payment.plan,
  },
  {
    key: 'status',
    label: t('PAYPHONE.HISTORY_TABLE.STATUS'),
    sortKey: 'status',
    priority: 'essential',
    minWidth: 9,
    maxWidth: 12,
    subtitle: true,
    value: statusLabel,
    filter: {
      options: statusOptions.value,
      value: payment => payment.status,
    },
  },
  {
    key: 'amount',
    label: t('PAYPHONE.HISTORY_TABLE.AMOUNT'),
    sortKey: 'amount',
    priority: 'essential',
    numeric: true,
    minWidth: 10,
    maxWidth: 12,
    subtitle: true,
    value: amountText,
    sortValue: payment => payment.amount,
  },
]);
</script>

<template>
  <ListTable
    state-key="payphone-history"
    compact
    :label="t('PAYPHONE.HISTORY')"
    :count-label="
      count => t('PAYPHONE.HISTORY_TABLE.COUNT', count, { n: count })
    "
    :columns="columns"
    :rows="rows"
  >
    <template #cell-amount="{ row }">
      <AccountingAmount :amount="row.amount / 100" :currency="row.currency" />
    </template>
    <template #card-status="{ row }">
      <span class="block break-all text-xs">
        {{ row.client_transaction_id }}
      </span>
    </template>
  </ListTable>
</template>
