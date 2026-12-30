<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { formatSaleAmount } from 'dashboard/helper/saleAmount';

const props = defineProps({
  amount: { type: [Number, String], required: true },
  currency: { type: String, default: 'USD' },
  locale: { type: String, default: '' },
});
const { locale: uiLocale } = useI18n();
const parts = computed(() =>
  formatSaleAmount(props.amount, props.currency, props.locale || uiLocale.value)
);
</script>

<template>
  <span
    class="inline-flex w-full min-w-0 items-baseline justify-between gap-2 tabular-nums whitespace-nowrap"
  >
    <span>{{ parts.symbol }}</span>
    <span>{{ parts.number }}</span>
  </span>
</template>
