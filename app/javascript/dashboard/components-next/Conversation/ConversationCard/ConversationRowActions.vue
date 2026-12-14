<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'next/button/Button.vue';
import { CHAT_ACTION_TOOLTIP_CLASS } from 'dashboard/helper/chatActionTooltip';

const props = defineProps({
  resolved: { type: Boolean, default: false },
  unread: { type: Boolean, default: false },
  expanded: { type: Boolean, default: false },
  disabled: { type: Boolean, default: false },
});
defineEmits(['status', 'read', 'menu']);
const { t } = useI18n();
const statusLabel = computed(() =>
  props.resolved
    ? t('CONVERSATION.CARD_CONTEXT_MENU.REOPEN')
    : t('CONVERSATION.CARD_CONTEXT_MENU.RESOLVED')
);
const readLabel = computed(() =>
  props.unread
    ? t('CONVERSATION.CARD_CONTEXT_MENU.MARK_AS_READ')
    : t('CONVERSATION.CARD_CONTEXT_MENU.MARK_AS_UNREAD')
);
</script>

<template>
  <div
    class="absolute end-0 top-1/2 -translate-y-1/2 flex items-center justify-end w-11 h-10 [@media(hover:hover)_and_(pointer:fine)]:w-[4.75rem] [@media(hover:hover)_and_(pointer:fine)]:h-6 gap-0.5 [@media(hover:hover)_and_(pointer:fine)]:pointer-events-none [@media(hover:hover)_and_(pointer:fine)]:opacity-0 group-hover:opacity-100 group-hover:pointer-events-auto group-focus-within:opacity-100 group-focus-within:pointer-events-auto"
    @click.stop
  >
    <Button
      v-tooltip="{
        content: statusLabel,
        popperClass: CHAT_ACTION_TOOLTIP_CLASS,
      }"
      intent="tertiary"
      size="xs"
      :icon="resolved ? 'i-lucide-undo-2' : 'i-lucide-check'"
      :aria-label="statusLabel"
      :disabled="disabled"
      class="hidden [@media(hover:hover)_and_(pointer:fine)]:inline-flex !size-6 !p-0 !outline-0 !shadow-none !bg-transparent hover:enabled:!bg-n-alpha-2 focus-visible:!bg-n-alpha-2 [&>span]:!size-4 focus-visible:ring-2 focus-visible:ring-n-brand"
      @click="$emit('status')"
    />
    <Button
      v-tooltip="{ content: readLabel, popperClass: CHAT_ACTION_TOOLTIP_CLASS }"
      intent="tertiary"
      size="xs"
      :icon="unread ? 'i-lucide-mail-open' : 'i-lucide-mail'"
      :aria-label="readLabel"
      :disabled="disabled"
      class="hidden [@media(hover:hover)_and_(pointer:fine)]:inline-flex !size-6 !p-0 !outline-0 !shadow-none !bg-transparent hover:enabled:!bg-n-alpha-2 focus-visible:!bg-n-alpha-2 [&>span]:!size-4 focus-visible:ring-2 focus-visible:ring-n-brand"
      @click="$emit('read')"
    />
    <Button
      v-tooltip="{
        content: $t('CONVERSATION.CARD_CONTEXT_MENU.ACTIONS'),
        popperClass: CHAT_ACTION_TOOLTIP_CLASS,
      }"
      intent="tertiary"
      size="xs"
      icon="i-lucide-chevron-down"
      :aria-label="$t('CONVERSATION.CARD_CONTEXT_MENU.ACTIONS')"
      aria-haspopup="menu"
      :aria-expanded="expanded"
      :disabled="disabled"
      class="!w-11 !h-10 [@media(hover:hover)_and_(pointer:fine)]:!size-6 !p-0 !outline-0 !shadow-none !bg-transparent hover:enabled:!bg-n-alpha-2 focus-visible:!bg-n-alpha-2 [&>span]:!size-4 focus-visible:ring-2 focus-visible:ring-n-brand"
      @click="$emit('menu', $event)"
    />
  </div>
</template>
