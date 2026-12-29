<script setup>
defineProps({
  columns: { type: Array, required: true },
  row: { type: Object, required: true },
});
</script>

<template>
  <span
    class="flex min-w-0 flex-wrap items-baseline gap-x-1 text-ctl font-normal text-n-slate-11"
  >
    <template v-for="(column, index) in columns" :key="column.key">
      <template v-if="column.value?.(row) || row[column.key]">
        <span v-if="index" aria-hidden="true">·</span>
        <span :class="column.name ? 'min-w-0 truncate' : 'whitespace-nowrap'">
          {{ column.value ? column.value(row) : row[column.key] }}
        </span>
      </template>
    </template>
  </span>
</template>
