<script setup>
import BaseBubble from './Base.vue';
import MediaGrid from '../media/MediaGrid.vue';
import { useMessageContext } from '../provider.js';

const emit = defineEmits(['error']);
const { attachments } = useMessageContext();
</script>

<template>
  <BaseBubble media class="overflow-hidden" data-bubble-name="video">
    <MediaGrid :items="attachments" @error="emit('error')" />
  </BaseBubble>
</template>
