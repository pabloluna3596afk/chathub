<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useSnakeCase } from 'dashboard/composables/useTransformKeys';
import MessagePreview from 'dashboard/components-next/Conversation/ConversationCard/MessagePreview.vue';

const props = defineProps({ message: { type: Object, default: null } });
const { t } = useI18n();
const message = computed(() => {
  const value = useSnakeCase(props.message || {}, { deep: true });
  if (!value.attachments?.length) delete value.attachments;
  return value;
});
const author = computed(() => {
  const value = message.value;
  if (value.author === 'agent' && value.author_name) return value.author_name;
  return t(
    `SALES_PIPELINE.MESSAGE_AUTHORS.${value.author || (value.incoming ? 'contact' : 'agent')}`
  );
});
</script>

<template>
  <MessagePreview
    v-if="message"
    :message="message"
    multi-line
    :preview-lines="3"
    class="!text-[0.8125rem] !leading-[1.125rem]"
    :default-empty-message="$t('SALES_PIPELINE.NO_MESSAGE')"
  >
    <template v-if="props.message" #prefix>
      <span class="font-medium">{{ author }}: </span>
    </template>
  </MessagePreview>
</template>
