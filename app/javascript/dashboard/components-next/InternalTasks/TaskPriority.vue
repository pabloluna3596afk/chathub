<script setup>
import CardPriorityIcon from 'next/Conversation/ConversationCard/CardPriorityIcon.vue';

defineProps({ priority: { type: String, required: true } });
</script>

<template>
  <span class="inline-flex min-w-0 items-center gap-1.5">
    <CardPriorityIcon
      :priority="priority === 'normal' ? '' : priority"
      show-empty
    />
    <span class="truncate">{{
      $t(`INTERNAL_TASKS.PRIORITY.${priority.toUpperCase()}`)
    }}</span>
  </span>
</template>
