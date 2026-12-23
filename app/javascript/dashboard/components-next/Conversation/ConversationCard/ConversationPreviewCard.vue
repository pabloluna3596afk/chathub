<script setup>
import { computed, ref, watch, nextTick } from 'vue';
import { useResizeObserver, useScroll } from '@vueuse/core';
import { useMapGetter } from 'dashboard/composables/store';
import { CHAT_ACTION_MENU_CLASS } from 'dashboard/helper/chatActionMenu';
import HoverPreviewMessage from './HoverPreviewMessage.vue';

const props = defineProps({
  conversation: { type: Object, required: true },
  messages: { type: Array, required: true },
  touch: { type: Boolean, default: false },
});
const messageArea = ref(null);
const { isScrolling } = useScroll(messageArea, { idle: 650 });
const messageContent = ref(null);
const overflowing = ref(false);
const measureOverflow = () => {
  const area = messageArea.value;
  overflowing.value = !!area && area.scrollHeight > area.clientHeight + 1;
};
const scrollToLatest = () => {
  if (props.touch && messageArea.value)
    messageArea.value.scrollTop = messageArea.value.scrollHeight;
};
useResizeObserver([messageArea, messageContent], () => {
  scrollToLatest();
  measureOverflow();
});
watch(
  () => props.messages,
  async () => {
    await nextTick();
    scrollToLatest();
    measureOverflow();
  },
  { immediate: true, flush: 'post' }
);
const getInbox = useMapGetter('inboxes/getInbox');
const inbox = computed(() => getInbox.value(props.conversation.inbox_id));
const contact = computed(() => props.conversation.meta?.sender || {});
const subject = computed(() =>
  inbox.value.channel_type === 'Channel::Email'
    ? props.messages.at(-1)?.content_attributes?.email?.subject ||
      props.conversation.additional_attributes?.mail_subject
    : null
);
</script>

<template>
  <section
    id="conversation-hover-preview"
    :role="touch ? 'group' : 'tooltip'"
    :aria-label="$t('CHAT_LIST.HOVER_PREVIEW.LABEL')"
    class="flex min-h-0 !w-fit !min-w-[12.5rem] !max-w-[21.25rem] flex-col gap-1.5 overflow-hidden !p-2.5 text-[0.8125rem]/4 motion-reduce:transition-none"
    :class="[
      CHAT_ACTION_MENU_CLASS,
      touch ? 'max-h-full !max-w-full' : 'pointer-events-none',
    ]"
  >
    <header v-if="touch" class="shrink-0 truncate font-medium">
      {{ contact.name }}
    </header>
    <p
      v-if="subject"
      class="m-0 shrink-0 truncate text-[0.8125rem]/4 font-medium"
    >
      {{ subject }}
    </p>
    <div
      ref="messageArea"
      :data-scrolling="isScrolling"
      class="min-h-0"
      :class="[
        touch
          ? 'scrollbar-overlay max-h-[13.25rem] overscroll-contain'
          : 'max-h-[min(18.75rem,calc(100vh-11rem))] overflow-hidden',
        !touch &&
          overflowing &&
          '[mask-image:linear-gradient(to_bottom,black_calc(100%_-_1.5rem),transparent)]',
      ]"
    >
      <div
        ref="messageContent"
        class="grid gap-1.5 pb-0.5"
        :class="touch && 'scrollbar-content pe-2'"
      >
        <HoverPreviewMessage
          v-for="message in messages"
          :key="message.id"
          :message="message"
        />
        <p
          v-if="!messages.length"
          class="m-0 text-[0.8125rem]/4 text-n-slate-11"
        >
          {{ $t('CHAT_LIST.NO_MESSAGES') }}
        </p>
      </div>
    </div>
  </section>
</template>
