<script setup>
import Button from 'next/button/Button.vue';

defineProps({
  resolved: { type: Boolean, default: false },
  unread: { type: Boolean, default: false },
  expanded: { type: Boolean, default: false },
  disabled: { type: Boolean, default: false },
});
defineEmits(['status', 'read', 'menu']);
</script>

<template>
  <div
    class="flex items-center justify-end h-11 [@media(hover:hover)_and_(pointer:fine)]:h-8 gap-1"
    @click.stop
  >
    <Button
      intent="tertiary"
      :icon="resolved ? 'i-lucide-undo-2' : 'i-lucide-check'"
      :aria-label="
        $t(
          resolved
            ? 'CONVERSATION.CARD_CONTEXT_MENU.REOPEN'
            : 'CONVERSATION.CARD_CONTEXT_MENU.RESOLVED'
        )
      "
      :disabled="disabled"
      class="hidden [@media(hover:hover)_and_(pointer:fine)]:inline-flex !size-7 !p-0 opacity-0 group-hover:opacity-100 group-focus-within:opacity-100 focus-visible:ring-2 focus-visible:ring-n-brand"
      @click="$emit('status')"
    />
    <Button
      intent="tertiary"
      :icon="unread ? 'i-lucide-mail-open' : 'i-lucide-mail'"
      :aria-label="
        $t(
          unread
            ? 'CONVERSATION.CARD_CONTEXT_MENU.MARK_AS_READ'
            : 'CONVERSATION.CARD_CONTEXT_MENU.MARK_AS_UNREAD'
        )
      "
      :disabled="disabled"
      class="hidden [@media(hover:hover)_and_(pointer:fine)]:inline-flex !size-7 !p-0 opacity-0 group-hover:opacity-100 group-focus-within:opacity-100 focus-visible:ring-2 focus-visible:ring-n-brand"
      @click="$emit('read')"
    />
    <Button
      intent="tertiary"
      icon="i-lucide-ellipsis"
      :aria-label="$t('CONVERSATION.CARD_CONTEXT_MENU.ACTIONS')"
      aria-haspopup="menu"
      :aria-expanded="expanded"
      :disabled="disabled"
      class="!size-11 [@media(hover:hover)_and_(pointer:fine)]:!size-7 !p-0 [@media(hover:hover)_and_(pointer:fine)]:opacity-0 group-hover:opacity-100 group-focus-within:opacity-100 focus-visible:ring-2 focus-visible:ring-n-brand"
      @click="$emit('menu', $event)"
    />
  </div>
</template>
