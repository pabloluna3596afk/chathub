<script setup>
import Icon from 'next/icon/Icon.vue';
import SidebarUnreadBadge from './SidebarUnreadBadge.vue';

defineProps({
  label: { type: String, required: true },
  active: { type: Boolean, default: false },
  badgeCount: { type: [Number, String], default: 0 },
});
</script>

<template>
  <div class="flex min-w-0 flex-1 items-center gap-2">
    <Icon
      icon="i-lucide-tag"
      class="size-[0.9375rem] shrink-0"
      :class="
        active
          ? 'text-n-brand'
          : 'text-crm-menu-text dark:text-crm-menu-text-dark'
      "
    />
    <span class="min-w-0 flex-1 truncate">{{ label }}</span>
    <SidebarUnreadBadge :count="badgeCount" />
  </div>
</template>
