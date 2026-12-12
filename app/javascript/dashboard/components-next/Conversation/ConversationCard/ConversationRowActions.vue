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
    class="absolute end-0 top-1/2 -translate-y-1/2 flex items-center justify-end w-11 h-10 [@media(hover:hover)_and_(pointer:fine)]:w-24 [@media(hover:hover)_and_(pointer:fine)]:h-7 gap-1 [@media(hover:hover)_and_(pointer:fine)]:pointer-events-none [@media(hover:hover)_and_(pointer:fine)]:opacity-0 group-hover:opacity-100 group-hover:pointer-events-auto group-focus-within:opacity-100 group-focus-within:pointer-events-auto"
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
      class="hidden [@media(hover:hover)_and_(pointer:fine)]:inline-flex !size-7 !p-0 focus-visible:ring-2 focus-visible:ring-n-brand"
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
      class="hidden [@media(hover:hover)_and_(pointer:fine)]:inline-flex !size-7 !p-0 focus-visible:ring-2 focus-visible:ring-n-brand"
      @click="$emit('read')"
    />
    <Button
      intent="tertiary"
      icon="i-lucide-chevron-down"
      :aria-label="$t('CONVERSATION.CARD_CONTEXT_MENU.ACTIONS')"
      aria-haspopup="menu"
      :aria-expanded="expanded"
      :disabled="disabled"
      class="!w-11 !h-10 [@media(hover:hover)_and_(pointer:fine)]:!size-7 !p-0 focus-visible:ring-2 focus-visible:ring-n-brand"
      @click="$emit('menu', $event)"
    />
  </div>
</template>
