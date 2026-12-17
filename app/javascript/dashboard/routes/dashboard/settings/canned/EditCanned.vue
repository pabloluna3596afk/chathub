<script setup>
import CannedResponseDialog from './CannedResponseDialog.vue';
defineProps({
  id: { type: Number, required: true },
  edcontent: { type: String, default: '' },
  edshortCode: { type: String, default: '' },
  edcategory: { type: String, default: '' },
  edvisibility: { type: String, default: 'personal' },
  files: { type: Array, default: () => [] },
  inlineImages: { type: Array, default: () => [] },
  categories: { type: Array, default: () => [] },
  onClose: { type: Function, default: () => {} },
});
</script>

<template>
  <CannedResponseDialog
    :canned-response="{
      id,
      content: edcontent,
      short_code: edshortCode,
      category: edcategory,
      visibility: edvisibility,
      files,
      inline_images: inlineImages,
    }"
    :categories="categories"
    @close="onClose"
  />
</template>
