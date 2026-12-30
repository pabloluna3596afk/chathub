<script setup>
import { computed } from 'vue';

const props = defineProps({
  columns: { type: Array, required: true },
  row: { type: Object, required: true },
});
const entries = computed(() =>
  props.columns
    .map(column => ({
      column,
      value: column.value ? column.value(props.row) : props.row[column.key],
    }))
    .filter(entry => entry.value)
);
</script>

<template>
  <span
    class="flex min-w-0 flex-wrap items-baseline gap-x-1 text-ctl font-normal text-n-slate-11"
  >
    <template v-for="({ column, value }, index) in entries" :key="column.key">
      <span v-if="index" aria-hidden="true">·</span>
      <span :class="column.name ? 'min-w-0 truncate' : 'whitespace-nowrap'">
        {{ value }}
      </span>
    </template>
  </span>
</template>
