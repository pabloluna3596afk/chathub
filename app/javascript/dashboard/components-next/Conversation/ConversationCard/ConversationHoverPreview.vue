<script setup>
import { Dropdown } from 'floating-vue';
import ConversationPreviewCard from './ConversationPreviewCard.vue';

defineProps({
  conversation: { type: Object, required: true },
  messages: { type: Array, required: true },
  referenceNode: { type: Function, required: true },
});
</script>

<template>
  <Dropdown
    :key="conversation.id"
    :reference-node="referenceNode"
    :triggers="[]"
    :popper-triggers="[]"
    shown
    :auto-hide="false"
    :delay="0"
    :distance="8"
    :flip="false"
    :shift-cross-axis="false"
    :overflow-padding="8"
    no-auto-focus
    placement="right-start"
    strategy="fixed"
    container="body"
    popper-class="!pointer-events-none z-50 [&_*]:!pointer-events-none [&_.v-popper\_\_inner]:!p-0 [&_.v-popper\_\_inner]:!border-0 [&_.v-popper\_\_inner]:!bg-transparent [&_.v-popper\_\_inner]:!shadow-none [&_.v-popper\_\_arrow-container]:hidden [&_.v-popper\_\_wrapper]:!transition-none"
  >
    <template #popper>
      <ConversationPreviewCard
        :conversation="conversation"
        :messages="messages"
      />
    </template>
  </Dropdown>
</template>
