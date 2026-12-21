<script setup>
import Button from 'next/button/Button.vue';
import { CHAT_ACTION_TOOLTIP_CLASS } from 'dashboard/helper/chatActionTooltip';
import { useMessageContext } from './provider.js';

const { id, messageActions } = useMessageContext();
</script>

<!-- eslint-disable-next-line vue/no-root-v-if -->
<template>
  <Button
    v-if="messageActions?.visible.value"
    :ref="messageActions.setTrigger"
    v-tooltip="{
      content: $t('CONVERSATION.CONTEXT_MENU.ACTIONS'),
      popperClass: CHAT_ACTION_TOOLTIP_CLASS,
    }"
    size="xs"
    intent="tertiary"
    icon="i-lucide-chevron-down"
    :aria-label="$t('CONVERSATION.CONTEXT_MENU.ACTIONS')"
    aria-haspopup="menu"
    :aria-expanded="messageActions.expanded.value"
    :aria-controls="
      messageActions.expanded.value ? `message-actions-${id}` : undefined
    "
    @click.stop="messageActions.open"
  />
</template>
