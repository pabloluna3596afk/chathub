<script setup>
import { CHAT_ACTION_MENU_SEPARATOR_CLASS } from 'dashboard/helper/chatActionMenu';
defineProps({ compact: { type: Boolean, default: false } });
</script>

<template>
  <component
    :is="compact ? 'li' : 'div'"
    role="separator"
    :class="
      compact
        ? CHAT_ACTION_MENU_SEPARATOR_CLASS
        : 'h-0 border-b border-n-strong -mx-2'
    "
  />
</template>
