<script setup>
import CannedResponseDialog from './CannedResponseDialog.vue';
defineProps({
  responseContent: { type: String, default: '' },
  categories: { type: Array, default: () => [] },
  onClose: { type: Function, default: () => {} },
});
</script>

<template>
  <CannedResponseDialog
    :canned-response="{ content: responseContent }"
    :categories="categories"
    @close="onClose"
  />
</template>
