<script setup>
import BaseBubble from './Base.vue';
import MediaGrid from '../media/MediaGrid.vue';
import { useMessageContext } from '../provider';
import { computed } from 'vue';
import { MESSAGE_VARIANTS } from '../constants';

const { attachments, content, contentType, variant } = useMessageContext();
const isSticker = computed(() => contentType.value === 'sticker');
</script>

<template>
  <BaseBubble
    class="overflow-hidden"
    media
    :content-class="
      isSticker
        ? 'p-0'
        : variant === MESSAGE_VARIANTS.PRIVATE
          ? 'p-1 [&_button]:mx-0 [&_button]:w-auto'
          : ''
    "
    data-bubble-name="image"
  >
    <MediaGrid :items="attachments" :caption="content || ''" />
  </BaseBubble>
</template>
