<script setup>
import { computed } from 'vue';
import { CRM_COUNTER_SURFACE } from './sidebarStyles';

const props = defineProps({
  count: { type: [Number, String], default: 0 },
  tone: {
    type: String,
    default: 'default',
    validator: value =>
      ['default', 'attention', 'urgent', 'success', 'danger'].includes(value),
  },
});

const normalizedCount = computed(() => {
  const count = Number(props.count);
  return Number.isFinite(count) && count > 0 ? count : 0;
});

const displayCount = computed(() =>
  normalizedCount.value > 99 ? '99+' : String(normalizedCount.value)
);
</script>

<template>
  <span
    v-if="normalizedCount > 0"
    data-test-id="sidebar-unread-badge"
    class="box-border border border-solid border-crm-menu-light dark:border-crm-menu-dark"
    :class="[
      CRM_COUNTER_SURFACE,
      tone === 'danger' && '!bg-n-counter-danger !text-white',
    ]"
    :data-tone="tone"
  >
    {{ displayCount }}
  </span>
  <span v-else class="hidden" />
</template>
