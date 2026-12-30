<script setup>
import { computed } from 'vue';
import BaseBubble from './Base.vue';
import WhatsappTemplateContent from './WhatsappTemplateContent.vue';
import { useMessageContext } from '../provider.js';

const { content, contentAttributes, additionalAttributes, attachments } =
  useMessageContext();
const template = computed(() => {
  const snapshot =
    contentAttributes.value.whatsappTemplate ??
    additionalAttributes.value.templateParams;
  return {
    ...snapshot,
    buttons: snapshot?.buttons ?? contentAttributes.value.templateButtons ?? [],
  };
});
</script>

<template>
  <BaseBubble
    class="w-[29rem] max-w-full"
    content-class="px-3 pt-3"
    data-bubble-name="whatsapp-template"
  >
    <WhatsappTemplateContent
      :content="content"
      :template="template"
      :attachments="attachments"
    />
  </BaseBubble>
</template>
