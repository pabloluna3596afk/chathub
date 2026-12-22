<script setup>
import { computed } from 'vue';
import { CRM_COUNTER_SURFACE } from './sidebarStyles';

const props = defineProps({
  count: { type: [Number, String], default: 0 },
  tone: {
    type: String,
    default: 'default',
    validator: value =>
      ['default', 'attention', 'urgent', 'success'].includes(value),
  },
});

const normalizedCount = computed(() => {
  const count = Number(props.count);
  return Number.isFinite(count) && count > 0 ? count : 0;
});

const displayCount = computed(() =>
  normalizedCount.value > 99 ? '99+' : String(normalizedCount.value)
);

const toneClass = computed(() => {
  if (props.tone === 'urgent') {
    return 'bg-n-ruby-4 text-n-ruby-11 dark:bg-n-ruby-5';
  }
  if (props.tone === 'attention') {
    return 'bg-n-amber-4 text-n-amber-11 dark:bg-n-amber-5';
  }
  if (props.tone === 'success') {
    return 'bg-n-teal-3 text-n-teal-11 dark:bg-n-teal-4';
  }
  return '';
});
</script>

<template>
  <span
    v-if="normalizedCount > 0"
    data-test-id="sidebar-unread-badge"
    :class="[CRM_COUNTER_SURFACE, toneClass]"
  >
    {{ displayCount }}
  </span>
  <span v-else class="hidden" />
</template>
