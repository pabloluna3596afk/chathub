<script setup>
import { nextTick, ref } from 'vue';
import WootDatePicker from 'dashboard/components/ui/DatePicker/DatePicker.vue';
import { DATE_RANGE_TYPES } from 'dashboard/components/ui/DatePicker/helpers/DatePickerHelper';

// Calendar for a custom date window. The filter in the bar is its button, so the
// button of the calendar itself is hidden.
const props = defineProps({
  since: { type: Number, default: null },
  until: { type: Number, default: null },
});
const emit = defineEmits(['apply', 'close']);

const root = ref(null);
const dateRange = ref(
  props.since && props.until
    ? [new Date(props.since * 1000), new Date(props.until * 1000)]
    : []
);
const rangeType = ref(DATE_RANGE_TYPES.CUSTOM_RANGE);

const close = async () => {
  const filterButton = root.value
    ?.closest('[data-testid="list-toolbar"]')
    ?.querySelector('[data-testid="filter-range"], button[aria-haspopup]');
  emit('close');
  await nextTick();
  filterButton?.focus({ preventScroll: true });
};
</script>

<template>
  <div ref="root" class="absolute start-0 top-0 h-ctl">
    <WootDatePicker
      v-model:date-range="dateRange"
      v-model:range-type="rangeType"
      :has-applied-range="false"
      class="h-full [&>div:first-child]:invisible [&>div:first-child]:w-0 [&>div:first-child]:overflow-hidden"
      @close="close"
      @date-range-changed="emit('apply', $event)"
    />
  </div>
</template>
