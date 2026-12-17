<script setup>
import { computed, ref } from 'vue';
import { downloadFile } from '@chatwoot/utils';
import { downloadAttachment } from '../media/attachment';

import MessageMeta from '../MessageMeta.vue';
import Button from 'next/button/Button.vue';
import { CHAT_ACTION_TOOLTIP_CLASS } from 'dashboard/helper/chatActionTooltip';
import CaptainGenerationDetails from '../CaptainGenerationDetails.vue';
import { hasCaptainDetails } from '../helpers/captainDecision';
import { useMessageSource } from 'dashboard/composables/useMessageSource';
import ReplyPreview from '../ReplyPreview.vue';

import { useMessageContext } from '../provider.js';

import { ATTACHMENT_TYPES, MESSAGE_VARIANTS, ORIENTATION } from '../constants';
import { CHAT_SKIN } from 'dashboard/helper/chatSkin';

const props = defineProps({
  hideMeta: { type: Boolean, default: false },
  captainDetailsAtStart: { type: Boolean, default: false },
  contentClass: { type: [String, Array, Object], default: '' },
  media: { type: Boolean, default: false },
});

const {
  id,
  content,
  attachments,
  messageActions,
  sender,
  senderType,
  contentAttributes,
  contentType,
  variant,
  orientation,
  inReplyTo,
  shouldGroupWithNext,
} = useMessageContext();
const { icon: sourceIcon } = useMessageSource(contentAttributes);
const showCaptain = computed(() =>
  hasCaptainDetails({
    sender: sender?.value,
    senderType: senderType?.value,
    contentAttributes: contentAttributes?.value,
  })
);
const SHORT_MESSAGE_LENGTH = 3;
const isShortText = computed(() => {
  const text = content.value?.trim();
  return (
    !attachments.value?.length &&
    text?.length > 0 &&
    text.length <= SHORT_MESSAGE_LENGTH
  );
});
const isSticker = computed(() => contentType?.value === 'sticker');
const mediaLayout = computed(
  () => props.media && variant.value !== MESSAGE_VARIANTS.PRIVATE
);
const mediaAttachments = computed(
  () =>
    attachments?.value?.filter(({ fileType }) =>
      [
        ATTACHMENT_TYPES.IMAGE,
        ATTACHMENT_TYPES.VIDEO,
        ATTACHMENT_TYPES.IG_REEL,
      ].includes(fileType)
    ) || []
);
const hasMediaActions = computed(() => mediaAttachments.value.length > 0);
const isDownloading = ref(false);
const download = async () => {
  isDownloading.value = true;
  await downloadAttachment(mediaAttachments.value[0], downloadFile);
  isDownloading.value = false;
};
const mediaActionClass =
  'pointer-events-auto !size-6 [@media(hover:none)]:!size-11 !p-0 !items-center !rounded-md !bg-n-black/70 hover:!bg-n-black/90 !text-white [&>span]:!size-5 focus-visible:ring-2 focus-visible:ring-n-brand';
const overlayMeta = computed(
  () => mediaLayout.value && !content.value?.trim() && !isSticker.value
);
const hasMediaCaption = computed(
  () => mediaLayout.value && !!content.value?.trim() && !isSticker.value
);

const variantBaseMap = {
  [MESSAGE_VARIANTS.AGENT]: CHAT_SKIN.bubble.outgoing,
  [MESSAGE_VARIANTS.PRIVATE]:
    'bg-n-solid-amber text-n-amber-12 [&_.prosemirror-mention-node]:font-semibold',
  [MESSAGE_VARIANTS.USER]: CHAT_SKIN.bubble.incoming,
  [MESSAGE_VARIANTS.ACTIVITY]:
    'bg-n-solid-2 shadow-sm px-3 py-1 text-n-slate-11 text-sm',
  [MESSAGE_VARIANTS.BOT]: CHAT_SKIN.bubble.outgoing,
  [MESSAGE_VARIANTS.TEMPLATE]: CHAT_SKIN.bubble.outgoing,
  [MESSAGE_VARIANTS.ERROR]: 'bg-n-ruby-4 text-n-ruby-12',
  [MESSAGE_VARIANTS.EMAIL]: 'w-full bg-n-slate-4',
  [MESSAGE_VARIANTS.UNSUPPORTED]:
    'bg-n-solid-amber border border-dashed border-n-amber-12 text-n-amber-12',
};

const menuGradient = computed(() => {
  if (
    [MESSAGE_VARIANTS.PRIVATE, MESSAGE_VARIANTS.UNSUPPORTED].includes(
      variant.value
    )
  )
    return 'from-n-solid-amber';
  if (variant.value === MESSAGE_VARIANTS.ERROR) return 'from-n-ruby-4';
  if (variant.value === MESSAGE_VARIANTS.EMAIL) return 'from-n-slate-4';
  return [
    MESSAGE_VARIANTS.AGENT,
    MESSAGE_VARIANTS.BOT,
    MESSAGE_VARIANTS.TEMPLATE,
  ].includes(variant.value)
    ? CHAT_SKIN.bubble.outgoingMenuGradient
    : CHAT_SKIN.bubble.incomingMenuGradient;
});

const orientationMap = {
  [ORIENTATION.LEFT]: 'left-bubble rounded-[0.875rem] rounded-es-none',
  [ORIENTATION.RIGHT]: 'right-bubble rounded-[0.875rem] rounded-ee-none',
  [ORIENTATION.CENTER]: 'rounded-md',
};

const messageClass = computed(() => {
  if (isSticker.value) return ['bg-transparent shadow-none', 'rounded-md'];
  const classToApply = [variantBaseMap[variant.value]];

  if (variant.value !== MESSAGE_VARIANTS.ACTIVITY) {
    classToApply.push(orientationMap[orientation.value], 'shadow-sm');
  } else {
    classToApply.push('rounded-full');
  }

  return classToApply;
});

const shouldShowMeta = computed(
  () =>
    !props.hideMeta &&
    (!shouldGroupWithNext.value || sourceIcon.value || showCaptain.value) &&
    variant.value !== MESSAGE_VARIANTS.ACTIVITY
);
const MESSAGE_META_SPACING = 'mt-1 px-2.5 pb-1.5';
const metaLayoutClass = computed(() => {
  if (overlayMeta.value)
    return 'pointer-events-none [&_time]:pointer-events-auto [&_button]:pointer-events-auto [&_button]:!text-white [&_button:hover]:!bg-white/20 [&_[role=img]]:pointer-events-auto absolute bottom-1.5 end-1.5 rounded-md bg-n-black/70 px-1.5 text-white';
  if (isSticker.value)
    return 'mt-1 ms-auto w-fit rounded-full bg-n-alpha-black2 px-2 py-1 text-n-slate-1 dark:text-n-slate-12';
  return MESSAGE_META_SPACING;
});
const metaClass = computed(() => [
  metaLayoutClass.value,
  'justify-end',
  { 'text-n-slate-11': !overlayMeta.value && !isSticker.value },
  {
    'dark:[&_time]:text-n-slate-12':
      !isSticker.value &&
      !overlayMeta.value &&
      variantBaseMap[variant.value] === CHAT_SKIN.bubble.outgoing,
  },
]);
</script>

<template>
  <div
    class="relative text-sm min-w-0"
    :class="[
      messageClass,
      {
        'p-[0.1875rem]': mediaLayout && !isSticker,
        'max-w-[20.375rem]': mediaLayout,
        'max-w-lg':
          !mediaLayout &&
          variant !== MESSAGE_VARIANTS.EMAIL &&
          variant !== MESSAGE_VARIANTS.ACTIVITY,
      },
    ]"
  >
    <div
      v-if="messageActions?.visible.value || hasMediaActions"
      data-message-actions-overlay
      class="pointer-events-none absolute inset-0 z-10 overflow-hidden rounded-[inherit] [@media(hover:hover)_and_(pointer:fine)]:opacity-0 group-hover/reply:opacity-100 group-focus-within/reply:opacity-100"
      :class="{ '!opacity-100': messageActions?.expanded.value }"
    >
      <div
        v-if="!hasMediaActions"
        data-message-actions-fade
        class="absolute end-0 top-0 h-12 w-20 max-w-full bg-[radial-gradient(ellipse_at_75%_25%,var(--tw-gradient-from)_25%,transparent_75%)] rtl:bg-[radial-gradient(ellipse_at_25%_25%,var(--tw-gradient-from)_25%,transparent_75%)]"
        :class="[
          menuGradient,
          {
            '!h-6 !w-10': isShortText,
          },
        ]"
      />
      <div :class="hasMediaActions ? 'absolute top-2 end-2 flex gap-0.5' : ''">
        <Button
          v-if="mediaAttachments.length === 1"
          size="xs"
          intent="tertiary"
          icon="i-lucide-download"
          :class="mediaActionClass"
          :aria-label="$t('CONVERSATION.DOWNLOAD')"
          :is-loading="isDownloading"
          :disabled="isDownloading"
          @click.stop="download"
        />
        <Button
          v-if="messageActions?.visible.value"
          :ref="messageActions.setTrigger"
          v-tooltip="{
            content: $t('CONVERSATION.CONTEXT_MENU.ACTIONS'),
            popperClass: CHAT_ACTION_TOOLTIP_CLASS,
          }"
          :size="hasMediaActions ? 'xs' : undefined"
          intent="tertiary"
          icon="i-lucide-chevron-down"
          :aria-label="$t('CONVERSATION.CONTEXT_MENU.ACTIONS')"
          aria-haspopup="menu"
          :aria-expanded="messageActions.expanded.value"
          :aria-controls="
            messageActions.expanded.value ? `message-actions-${id}` : undefined
          "
          :class="
            hasMediaActions
              ? mediaActionClass
              : [
                  'pointer-events-auto absolute end-1.5 top-1 !size-6 !max-w-full !p-0 !items-start !bg-transparent !text-n-slate-12 [&>span]:!size-5 [@media(hover:none)]:!top-0 focus-visible:ring-2 focus-visible:ring-n-brand',
                  { '!top-0 !end-0.5': isShortText },
                ]
          "
          @click.stop="messageActions.open"
        />
      </div>
    </div>
    <div
      data-bubble-content
      class="min-w-0"
      :class="[
        props.contentClass,
        {
          'pb-2':
            props.contentClass &&
            !shouldShowMeta &&
            !props.hideMeta &&
            variant !== MESSAGE_VARIANTS.ACTIVITY &&
            !mediaLayout &&
            !isSticker,
        },
      ]"
    >
      <ReplyPreview v-if="inReplyTo" data-reply-quote />
      <slot />
      <slot v-if="!mediaLayout" name="after" />
    </div>
    <div
      :class="hasMediaCaption ? '-mx-[0.1875rem] -mb-[0.1875rem]' : ''"
      :data-media-caption="hasMediaCaption || undefined"
    >
      <div v-if="hasMediaCaption" class="px-2.5 pt-1.5">
        <slot name="caption" />
      </div>
      <template v-if="shouldShowMeta">
        <CaptainGenerationDetails
          v-if="showCaptain && !props.captainDetailsAtStart"
          :message-id="id"
        >
          <template #meta="{ trigger }">
            <MessageMeta
              :show-timestamp="!shouldGroupWithNext"
              :on-media="overlayMeta"
              :class="metaClass"
            >
              <template #captain><component :is="trigger" /></template>
            </MessageMeta>
          </template>
        </CaptainGenerationDetails>
        <MessageMeta
          v-else
          :show-timestamp="!shouldGroupWithNext"
          :on-media="overlayMeta"
          :class="metaClass"
        />
      </template>
    </div>
    <slot v-if="mediaLayout" name="after" />
  </div>
</template>
