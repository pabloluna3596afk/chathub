<script setup>
import { computed } from 'vue';
import BaseBubble from './Base.vue';
import AudioChip from 'next/message/chips/Audio.vue';
import MessageActionsTrigger from '../MessageActionsTrigger.vue';
import { useMessageContext } from '../provider.js';

const { attachments } = useMessageContext();

const attachment = computed(() => {
  return attachments.value[0];
});
</script>

<template>
  <BaseBubble content-class="p-2" data-bubble-name="audio" inline-actions>
    <AudioChip
      :attachment="attachment"
      class="text-n-slate-12 skip-context-menu"
    >
      <template #actions>
        <MessageActionsTrigger
          class="shrink-0 !size-6 !p-0 [&>span]:!size-4 [@media(hover:none)]:!size-11 focus-visible:ring-2 focus-visible:ring-n-brand"
        />
      </template>
    </AudioChip>
  </BaseBubble>
</template>
