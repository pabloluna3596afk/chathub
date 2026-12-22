<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMessageFormatter } from 'shared/composables/useMessageFormatter';
import { useCamelCase } from 'dashboard/composables/useTransformKeys';
import { attachmentName } from 'next/message/media/attachment';
import { MESSAGE_TYPES } from 'next/message/constants';
import { CHAT_SKIN } from 'dashboard/helper/chatSkin';
import Icon from 'next/icon/Icon.vue';

const props = defineProps({
  message: { type: Object, required: true },
  touch: { type: Boolean, default: false },
});
const { locale } = useI18n();
const { getPlainText } = useMessageFormatter();
const outgoing = computed(
  () => props.message.message_type === MESSAGE_TYPES.OUTGOING
);
const secondaryTextClass = computed(() =>
  outgoing.value ? 'text-n-slate-11 dark:text-n-slate-12' : 'text-n-slate-11'
);
const bubbleClass = computed(() => {
  if (props.message.private) return 'bg-n-amber-3 text-n-amber-12';
  return outgoing.value
    ? `${CHAT_SKIN.bubble.outgoing} justify-self-end rounded-ss-[0.625rem] rounded-se`
    : CHAT_SKIN.bubble.incoming;
});
const text = computed(() => {
  const { content_attributes: attributes = {}, content } = props.message;
  return getPlainText(
    attributes.email?.text_content?.full ||
      content ||
      attributes.email?.html_content?.full ||
      ''
  );
});
const time = computed(() =>
  new Intl.DateTimeFormat(locale.value, {
    hour: '2-digit',
    minute: '2-digit',
  }).format(new Date(props.message.created_at * 1000))
);
const icons = {
  audio: 'i-lucide-mic',
  file: 'i-lucide-file',
  location: 'i-lucide-map-pin',
  video: 'i-lucide-video',
  image: 'i-lucide-image',
};
const fileName = attachment =>
  attachmentName(useCamelCase(attachment)) || attachment.fallback_title;
</script>

<template>
  <div
    class="max-w-[94%] justify-self-start rounded-[0.625rem] rounded-ss px-2.5 pt-1.5 pb-1 shadow-sm [overflow-wrap:anywhere]"
    :class="[
      bubbleClass,
      touch
        ? 'text-[0.9375rem] leading-[1.3125rem]'
        : 'text-[0.84375rem] leading-[1.1875rem]',
    ]"
  >
    <p
      v-if="message.private"
      class="mb-1 flex items-center gap-1 text-xs font-medium"
    >
      <Icon icon="i-lucide-lock-keyhole" class="size-3" />{{
        $t('CHAT_LIST.HOVER_PREVIEW.PRIVATE_NOTE')
      }}
    </p>
    <div
      v-for="attachment in message.attachments"
      :key="attachment.id"
      class="mb-1.5"
    >
      <img
        v-if="attachment.file_type === 'image'"
        :src="attachment.thumb_url || attachment.data_url"
        :alt="$t('CHAT_LIST.ATTACHMENTS.image.CONTENT')"
        class="h-[5.75rem] w-[12.5rem] rounded-lg object-cover"
      />
      <div
        v-else
        class="flex min-w-[11.875rem] items-center gap-2 text-xs"
        :class="secondaryTextClass"
      >
        <Icon
          :icon="icons[attachment.file_type] || 'i-lucide-file'"
          class="size-4 shrink-0"
        />
        <template v-if="attachment.file_type === 'audio'">
          <span
            class="flex-1 border-y-2 border-dotted border-n-slate-9 py-0.5"
          />
          <span>{{ $t('CHAT_LIST.ATTACHMENTS.audio.CONTENT') }}</span>
        </template>
        <span v-else>{{
          fileName(attachment) ||
          $t('CHAT_LIST.ATTACHMENTS.' + attachment.file_type + '.CONTENT')
        }}</span>
      </div>
    </div>
    <p
      v-if="message.message_type === MESSAGE_TYPES.TEMPLATE"
      class="mb-1 flex items-center gap-1 text-xs"
      :class="secondaryTextClass"
    >
      <Icon icon="i-lucide-layout-template" class="size-3" />{{
        $t('CHAT_LIST.HOVER_PREVIEW.TEMPLATE')
      }}
    </p>
    <p class="whitespace-pre-wrap">{{ text }}</p>
    <time
      class="block text-end text-[.6875rem]/[.875rem]"
      :class="secondaryTextClass"
    >
      {{ time }}
    </time>
  </div>
</template>
