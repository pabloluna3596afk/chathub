<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { CHAT_ACTION_TOOLTIP_CLASS } from 'dashboard/helper/chatActionTooltip';
import ChannelIcon from 'next/icon/ChannelIcon.vue';

const props = defineProps({ inbox: { type: Object, required: true } });
const { t } = useI18n();
const channel = computed(() => {
  const inbox = props.inbox;
  if (inbox.channel_type === 'Channel::Email') {
    if (inbox.provider === 'google') return 'Gmail';
    if (inbox.provider === 'microsoft') return 'Outlook';
    return t('CHAT_LIST.HOVER_PREVIEW.EMAIL');
  }
  if (inbox.channel_type === 'Channel::FacebookPage') return 'Messenger';
  if (inbox.channel_type === 'Channel::WebWidget')
    return t('CHAT_LIST.HOVER_PREVIEW.WEBSITE');
  if (inbox.channel_type === 'Channel::TwitterProfile') return 'X';
  if (inbox.channel_type === 'Channel::TwilioSms')
    return inbox.medium === 'whatsapp' ? 'WhatsApp' : 'SMS';
  if (inbox.channel_type === 'Channel::Whatsapp') return 'WhatsApp';
  return inbox.channel_type.replace('Channel::', '');
});
const label = computed(() =>
  t('CHAT_LIST.HOVER_PREVIEW.CHANNEL_INBOX', {
    channel: channel.value,
    inbox: props.inbox.name,
  })
);
</script>

<template>
  <button
    v-tooltip.right="{
      content: label,
      popperClass: CHAT_ACTION_TOOLTIP_CLASS,
      delay: { show: 250, hide: 0 },
    }"
    type="button"
    data-conversation-channel
    :aria-label="label"
    class="absolute -bottom-0.5 -end-1 z-20 flex size-4 cursor-pointer items-center justify-center rounded-full bg-n-solid-1 p-0 text-n-slate-12 outline-none after:absolute after:start-0 after:-top-2 after:size-8 hover:bg-n-slate-4 focus-visible:ring-2 focus-visible:ring-n-brand [@media(hover:none)]:after:-top-5 [@media(hover:none)]:after:size-11"
    @click.stop
    @pointerdown.stop
  >
    <ChannelIcon
      :inbox="inbox"
      :use-brand-icon="inbox.channel_type !== 'Channel::Tiktok'"
      class="size-[0.9375rem] shrink-0"
    />
  </button>
</template>
