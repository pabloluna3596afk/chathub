<script setup>
import {
  CHAT_ACTION_MENU_ROW_CLASS,
  CHAT_ACTION_MENU_NEUTRAL_CLASS,
  CHAT_ACTION_MENU_DESTRUCTIVE_CLASS,
} from 'dashboard/helper/chatActionMenu';
defineProps({
  chatMenu: { type: Boolean, default: false },
  selected: { type: Boolean, default: false },
  action: { type: String, default: '' },
  compact: { type: Boolean, default: false },
  disabled: { type: Boolean, default: false },
  title: { type: String, default: '' },
});

const emit = defineEmits(['click']);
</script>

<template>
  <button
    type="button"
    class="min-w-0 border-0 disabled:cursor-not-allowed disabled:pointer-events-none disabled:opacity-50"
    :class="[
      chatMenu
        ? [
            CHAT_ACTION_MENU_ROW_CLASS,
            action === 'delete'
              ? CHAT_ACTION_MENU_DESTRUCTIVE_CLASS
              : CHAT_ACTION_MENU_NEUTRAL_CLASS,
          ]
        : [
            'inline-flex items-center justify-start w-full text-start whitespace-nowrap transition-colors rounded-lg hover:bg-n-alpha-1 dark:hover:bg-n-alpha-2',
            compact ? 'h-7 gap-1.5 px-1.5 py-1' : 'h-8 gap-2 px-2 py-1.5',
            action === 'delete' ? 'text-n-ruby-11' : 'text-n-slate-12',
          ],
      selected ? 'bg-n-alpha-1 dark:bg-n-solid-active' : '',
    ]"
    :disabled="disabled"
    :title="title || undefined"
    @click="emit('click', $event)"
  >
    <slot />
  </button>
</template>
