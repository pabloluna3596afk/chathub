<script setup>
import { computed } from 'vue';

const props = defineProps({
  columns: { type: Array, required: true },
  row: { type: Object, required: true },
});
const visibleColumns = computed(() =>
  props.columns.filter(column => {
    const value = column.value
      ? column.value(props.row)
      : props.row[column.key];
    return value !== undefined && value !== null && value !== '';
  })
);
</script>

<template>
  <span
    class="flex min-w-0 flex-wrap items-baseline gap-x-1 text-ctl font-normal text-n-slate-11"
  >
    <template v-for="(column, index) in visibleColumns" :key="column.key">
      <span v-if="index" aria-hidden="true">·</span>
      <span :class="column.name ? 'min-w-0 truncate' : 'whitespace-nowrap'">
        {{ column.value ? column.value(row) : row[column.key] }}
      </span>
    </template>
  </span>
</template>
