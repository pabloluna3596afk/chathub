<script setup>
defineProps({
  header: {
    type: Object,
    required: true,
  },
});

const sortIconMap = {
  default: 'i-lucide-chevrons-up-down',
  asc: 'i-lucide-chevron-up',
  desc: 'i-lucide-chevron-down',
};
</script>

<template>
  <span
    aria-hidden="true"
    class="size-3 shrink-0"
    :class="[
      sortIconMap[header.column.getIsSorted() || 'default'],
      header.column.getIsSorted()
        ? 'text-n-brand'
        : 'opacity-0 group-hover/sort:opacity-100 group-focus-visible/sort:opacity-100',
    ]"
  />
</template>
