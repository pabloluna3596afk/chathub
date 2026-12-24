<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMessageFormatter } from 'shared/composables/useMessageFormatter';
import { useCamelCase } from 'dashboard/composables/useTransformKeys';
import { attachmentName } from 'next/message/media/attachment';
import { MESSAGE_TYPES } from 'next/message/constants';
import Icon from 'next/icon/Icon.vue';

const props = defineProps({
  message: { type: Object, required: true },
});
const { t, te } = useI18n();
const { getPlainText } = useMessageFormatter();
const outgoing = computed(
  () => props.message.message_type === MESSAGE_TYPES.OUTGOING
);
const text = computed(() => {
  const { content_attributes: attributes = {}, content } = props.message;
  return getPlainText(
    attributes.email?.text_content?.full ||
      content ||
      attributes.email?.html_content?.full ||
      ''
  );
});
const icons = {
  audio: 'i-lucide-mic',
  file: 'i-lucide-file',
  location: 'i-lucide-map-pin',
  video: 'i-lucide-video',
  image: 'i-lucide-image',
};
const fileName = attachment =>
  attachmentName(useCamelCase(attachment)) || attachment.fallback_title;
// Some shared items, such as Instagram posts and stories, have no label of their own.
const attachmentLabel = attachment => {
  const key = `CHAT_LIST.ATTACHMENTS.${attachment.file_type}.CONTENT`;
  return te(key) ? t(key) : t('CHAT_LIST.ATTACHMENTS.file.CONTENT');
};
const audioDuration = attachment => {
  if (!Number.isFinite(attachment.duration)) return '';
  const seconds = Math.floor(attachment.duration);
  return `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, '0')}`;
};
</script>

<template>
  <div class="grid min-w-0 gap-1 text-[0.8125rem]/4 [overflow-wrap:anywhere]">
    <p
      v-if="message.private || outgoing"
      class="m-0 text-[.6875rem]/[.875rem] font-medium text-n-slate-11"
    >
      {{
        message.private
          ? $t('CHAT_LIST.HOVER_PREVIEW.PRIVATE_NOTE')
          : $t('CHAT_LIST.HOVER_PREVIEW.YOU')
      }}
    </p>
    <div v-for="attachment in message.attachments" :key="attachment.id">
      <img
        v-if="attachment.file_type === 'image'"
        :src="attachment.thumb_url || attachment.data_url"
        :alt="$t('CHAT_LIST.ATTACHMENTS.image.CONTENT')"
        class="max-h-40 w-full rounded-md object-cover"
      />
      <div
        v-else
        class="flex min-w-0 items-center gap-2 text-[0.8125rem]/4 text-n-slate-11"
      >
        <Icon
          :icon="icons[attachment.file_type] || 'i-lucide-file'"
          class="size-[0.9375rem] shrink-0"
        />
        <template v-if="attachment.file_type === 'audio'">
          <span>{{ $t('CHAT_LIST.ATTACHMENTS.audio.CONTENT') }}</span>
          <span v-if="audioDuration(attachment)">{{
            audioDuration(attachment)
          }}</span>
        </template>
        <span v-else>{{
          fileName(attachment) || attachmentLabel(attachment)
        }}</span>
      </div>
      <p
        v-if="attachment.transcribed_text"
        class="mt-1 mb-0 whitespace-pre-wrap text-[0.8125rem]/4"
      >
        {{ attachment.transcribed_text }}
      </p>
    </div>
    <p
      v-if="message.message_type === MESSAGE_TYPES.TEMPLATE"
      class="m-0 flex items-center gap-1 text-xs text-n-slate-11"
    >
      <Icon icon="i-lucide-layout-template" class="size-3" />{{
        $t('CHAT_LIST.HOVER_PREVIEW.TEMPLATE')
      }}
    </p>
    <p v-if="text" class="m-0 whitespace-pre-wrap text-[0.8125rem]/4">
      {{ text }}
    </p>
  </div>
</template>
