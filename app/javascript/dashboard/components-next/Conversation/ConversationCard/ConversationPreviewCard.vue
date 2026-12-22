<script setup>
import { computed, ref, watch, nextTick } from 'vue';
import { useResizeObserver } from '@vueuse/core';
import { useI18n } from 'vue-i18n';
import { useMapGetter } from 'dashboard/composables/store';
import { CHAT_ACTION_MENU_CLASS } from 'dashboard/helper/chatActionMenu';
import Avatar from 'next/avatar/Avatar.vue';
import ChannelIcon from 'next/icon/ChannelIcon.vue';
import Icon from 'next/icon/Icon.vue';
import HoverPreviewMessage from './HoverPreviewMessage.vue';

const props = defineProps({
  conversation: { type: Object, required: true },
  messages: { type: Array, required: true },
  touch: { type: Boolean, default: false },
});
const messageArea = ref(null);
const scrollToLatest = () => {
  if (props.touch && messageArea.value)
    messageArea.value.scrollTop = messageArea.value.scrollHeight;
};
useResizeObserver(messageArea, scrollToLatest);
watch(
  () => props.messages,
  async () => {
    await nextTick();
    scrollToLatest();
  },
  { immediate: true, flush: 'post' }
);
const getInbox = useMapGetter('inboxes/getInbox');
const { t } = useI18n();
const inbox = computed(() => getInbox.value(props.conversation.inbox_id));
const contact = computed(() => props.conversation.meta?.sender || {});
const assignee = computed(() => props.conversation.meta?.assignee);
const subject = computed(() =>
  inbox.value.channel_type === 'Channel::Email'
    ? props.messages.at(-1)?.content_attributes?.email?.subject ||
      props.conversation.additional_attributes?.mail_subject
    : null
);
const channel = computed(() => {
  if (inbox.value.channel_type === 'Channel::Email') {
    if (inbox.value.provider === 'google') return 'Gmail';
    if (inbox.value.provider === 'microsoft') return 'Outlook';
    return t('CHAT_LIST.HOVER_PREVIEW.EMAIL');
  }
  if (inbox.value.channel_type === 'Channel::FacebookPage') return 'Messenger';
  if (inbox.value.channel_type === 'Channel::Whatsapp') return 'WhatsApp';
  if (inbox.value.channel_type === 'Channel::WebWidget')
    return t('CHAT_LIST.HOVER_PREVIEW.WEBSITE');
  if (inbox.value.channel_type === 'Channel::TwitterProfile') return 'X';
  if (inbox.value.channel_type === 'Channel::TwilioSms')
    return inbox.value.medium === 'whatsapp' ? 'WhatsApp' : 'SMS';
  if (inbox.value.channel_type === 'Channel::Sms') return 'SMS';
  if (inbox.value.channel_type === 'Channel::Api') return 'API';
  return inbox.value.channel_type.replace('Channel::', '');
});
</script>

<template>
  <section
    id="conversation-hover-preview"
    :role="touch ? 'group' : 'tooltip'"
    :aria-label="$t('CHAT_LIST.HOVER_PREVIEW.LABEL')"
    class="flex min-h-0 flex-col overflow-hidden !p-0 motion-reduce:transition-none"
    :class="[
      CHAT_ACTION_MENU_CLASS,
      touch ? 'h-full !w-full !min-w-0' : 'pointer-events-none !w-[21.25rem]',
    ]"
  >
    <header class="flex shrink-0 items-center gap-2.5 px-3.5 pt-3 pb-2.5">
      <Avatar
        :name="contact.name"
        :src="contact.thumbnail"
        :size="touch ? 36 : 32"
        rounded-full
      />
      <div class="min-w-0 flex-1">
        <p
          class="truncate font-semibold leading-[1.125rem]"
          :class="touch ? 'text-[0.9375rem]' : 'text-sm'"
        >
          {{ contact.name }}
        </p>
        <p
          class="flex min-w-0 items-center gap-1.5 text-xs leading-[1.125rem] text-n-slate-11"
        >
          <ChannelIcon
            :inbox="inbox"
            :use-brand-icon="inbox.channel_type !== 'Channel::Tiktok'"
            class="size-3.5 shrink-0 text-n-slate-12"
          />
          <span class="truncate">{{
            $t('CHAT_LIST.HOVER_PREVIEW.CHANNEL_INBOX', {
              channel,
              inbox: inbox.name,
            })
          }}</span>
        </p>
      </div>
      <span
        v-if="conversation.unread_count"
        class="shrink-0 rounded bg-n-alpha-2 px-1.5 py-0.5 text-[0.6875rem] text-n-slate-11"
      >
        {{
          $t('CHAT_LIST.HOVER_PREVIEW.UNREAD', {
            count: conversation.unread_count,
          })
        }}
      </span>
    </header>
    <p
      v-if="subject"
      class="shrink-0 truncate px-3.5 pb-1.5 text-[0.8125rem] font-semibold"
    >
      {{ subject }}
    </p>
    <div
      ref="messageArea"
      class="grid min-h-0 gap-1.5 bg-n-slate-2 px-3.5 py-2.5 dark:bg-n-background"
      :class="
        touch
          ? 'max-h-[13.25rem] overflow-y-auto overscroll-contain'
          : 'max-h-[min(18.75rem,calc(100vh-11rem))] overflow-hidden'
      "
    >
      <HoverPreviewMessage
        v-for="message in messages"
        :key="message.id"
        :message="message"
        :touch="touch"
      />
      <p v-if="!messages.length" class="text-sm text-n-slate-11">
        {{ $t('CHAT_LIST.NO_MESSAGES') }}
      </p>
    </div>
    <footer
      class="flex shrink-0 items-center gap-1.5 px-3.5 py-2 text-xs leading-[1.125rem] text-n-slate-11"
    >
      <Icon icon="i-lucide-user-round" class="size-3.5 shrink-0" />
      <span class="truncate">{{
        assignee?.name || $t('CHAT_LIST.HOVER_PREVIEW.UNASSIGNED')
      }}</span>
    </footer>
  </section>
</template>
