<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';

const props = defineProps({
  amount: { type: [Number, String], required: true },
  currency: { type: String, default: 'USD' },
});
const { locale } = useI18n();
const parts = computed(() =>
  new Intl.NumberFormat(locale.value, {
    style: 'currency',
    currency: props.currency,
    minimumFractionDigits: 2,
  }).formatToParts(Number(props.amount))
);
const symbol = computed(
  () => parts.value.find(part => part.type === 'currency').value
);
const number = computed(() =>
  parts.value
    .filter(part => !['currency', 'literal'].includes(part.type))
    .map(part => part.value)
    .join('')
);
</script>

<template>
  <span
    class="inline-flex w-full min-w-0 items-baseline justify-between gap-2 tabular-nums whitespace-nowrap"
  >
    <span>{{ symbol }}</span>
    <span>{{ number }}</span>
  </span>
</template>
