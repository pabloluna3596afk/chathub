<script setup>
import { useMediaQuery } from '@vueuse/core';
import Button from 'dashboard/components-next/button/Button.vue';
import { CHAT_ACTION_TOOLTIP_CLASS } from 'dashboard/helper/chatActionTooltip';

// Action beside the title of a settings list. On a phone only its icon fits.
defineProps({
  label: { type: String, required: true },
  mobileIcon: { type: String, default: 'i-lucide-plus' },
  // Icon that also goes with the text on a computer.
  icon: { type: String, default: '' },
});

const isMobile = useMediaQuery('(max-width: 767px)');
</script>

<template>
  <Button
    v-tooltip="{
      content: label,
      placement: 'bottom',
      popperClass: CHAT_ACTION_TOOLTIP_CLASS,
      disabled: !isMobile,
    }"
    type="button"
    size="sm"
    :icon="isMobile ? icon || mobileIcon : icon"
    :label="isMobile ? '' : label"
    :aria-label="isMobile ? label : undefined"
  />
</template>
