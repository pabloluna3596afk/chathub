<script setup>
import { computed, ref, watch } from 'vue';
import LabelSuggestionChip from './LabelSuggestionChip.vue';

// Mounts the chip only for chats that have had a proposal, and keeps it mounted once the proposal is gone so it can
// animate out. Every place that shows the chip goes through here, so they all enter and leave together.
const props = defineProps({
  chat: { type: Object, required: true },
  size: { type: String, default: 'card' },
});

const proposedChatId = ref(null);
// A list card does not replay the entrance each time the list mounts it again, only when the proposal arrives.
const arrived = ref(false);
watch(
  () => [props.chat.id, !!props.chat.label_suggestion],
  ([id, proposed], previous) => {
    arrived.value = !!previous && previous[0] === id && proposed;
    if (proposed) proposedChatId.value = id;
  },
  { immediate: true }
);
const mounted = computed(
  () => !!props.chat.label_suggestion || proposedChatId.value === props.chat.id
);
</script>

<template>
  <LabelSuggestionChip
    v-if="mounted"
    :key="chat.id"
    :chat="chat"
    :size="size"
    :appear="size !== 'card' || arrived"
  />
</template>
