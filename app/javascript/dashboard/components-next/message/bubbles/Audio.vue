<script setup>
import { computed } from 'vue';
import BaseBubble from './Base.vue';
import AudioChip from 'next/message/chips/Audio.vue';
import MessageActionsTrigger from '../MessageActionsTrigger.vue';
import { useMessageContext } from '../provider.js';

const { attachments, setReplyButtonAnchor } = useMessageContext();

const attachment = computed(() => {
  return attachments.value[0];
});
</script>

<template>
  <BaseBubble
    class="!bg-transparent"
    data-bubble-name="audio"
    hide-actions-overlay
  >
    <AudioChip
      :attachment="attachment"
      class="!w-80 max-w-full !bg-n-solid-2 p-2 text-n-slate-12 skip-context-menu"
      compact-controls
    >
      <template #actions>
        <MessageActionsTrigger class="shrink-0 [&>span]:size-4" />
      </template>
      <template #reply-anchor>
        <span
          :ref="setReplyButtonAnchor"
          class="pointer-events-none absolute inset-y-0 -inset-x-2"
        />
      </template>
    </AudioChip>
  </BaseBubble>
</template>
