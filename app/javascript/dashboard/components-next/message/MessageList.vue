<script setup>
import { computed, reactive, ref, useTemplateRef, watch } from 'vue';
import Message from './Message.vue';
import CampaignMessage from './CampaignMessage.vue';
import UnverifiedLinkPrompt from 'dashboard/components-next/Conversation/UnverifiedLinkPrompt.vue';
import { isMessageRenderable } from './helpers/messageVisibility';
import { withoutDuplicateHandoffs } from './helpers/captainDecision';
import { MESSAGE_TYPES } from './constants.js';
import { provideAutomaticAudioQueue } from './useAutomaticAudio';
import { useCamelCase } from 'dashboard/composables/useTransformKeys';
import { useMapGetter } from 'dashboard/composables/store.js';
import { useDarkMode } from 'dashboard/composables/useDarkMode';
import { useChatCanvas } from 'dashboard/composables/useChatCanvas';
import { chatPanelStyle } from 'dashboard/helper/chatSkin';
import MessageApi from 'dashboard/api/inbox/message.js';
import { useAccount } from 'dashboard/composables/useAccount';
import { useConversationTranslation } from 'dashboard/composables/useConversationTranslation';
import { useUISettings } from 'dashboard/composables/useUISettings';

/**
 * Props definition for the component
 * @typedef {Object} Props
 * @property {Array} readMessages - Array of read messages
 * @property {Array} unReadMessages - Array of unread messages
 * @property {Number} currentUserId - ID of the current user
 * @property {Boolean} isAnEmailChannel - Whether this is an email channel
 * @property {Object} inboxSupportsReplyTo - Inbox reply support configuration
 * @property {Array} messages - Array of all messages [These are not in camelcase]
 */
const props = defineProps({
  campaignHistory: { type: Array, default: () => [] },
  currentUserId: {
    type: Number,
    required: true,
  },
  firstUnreadId: {
    type: Number,
    default: null,
  },
  isAnEmailChannel: {
    type: Boolean,
    default: false,
  },
  inboxSupportsReplyTo: {
    type: Object,
    default: () => ({ incoming: false, outgoing: false }),
  },
  messages: {
    type: Array,
    default: () => [],
  },
});

const emit = defineEmits(['retry']);
const unverifiedLinkPrompt = ref(null);

const { currentAccount } = useAccount();
const currentChat = useMapGetter('getSelectedChat');
const panel = useTemplateRef('panel');
provideAutomaticAudioQueue(() => currentChat.value?.id, panel);
const { uiSettings } = useUISettings();
const requestedTranslations = new Set();
const translationProviderUnavailable = ref(false);
const { enabled: autoTranslateEnabled } = useConversationTranslation();

watch(
  () => [
    props.messages,
    autoTranslateEnabled.value,
    currentAccount.value?.id,
    currentChat.value?.id,
  ],
  async ([messages, isEnabled, accountId, conversationId]) => {
    if (!isEnabled || !accountId || !conversationId) return;

    const messageIds = messages
      .slice(-20)
      .filter(message => {
        const attributes = message.content_attributes || {};
        return (
          message.message_type === MESSAGE_TYPES.INCOMING &&
          !message.private &&
          message.content &&
          !['pending', 'failed'].includes(attributes.translation_status) &&
          !attributes.translations?.[
            uiSettings.value?.locale || currentAccount.value?.locale
          ] &&
          !requestedTranslations.has(message.id)
        );
      })
      .map(message => message.id);

    if (!messageIds.length) return;
    messageIds.forEach(id => requestedTranslations.add(id));

    try {
      await MessageApi.autoTranslate(conversationId, messageIds);
      translationProviderUnavailable.value = false;
    } catch {
      // Keep the request bounded to one attempt per message in this view.
      translationProviderUnavailable.value = true;
    }
  },
  { immediate: true, deep: true }
);

const allMessages = computed(() => {
  return withoutDuplicateHandoffs(
    useCamelCase(props.messages, {
      deep: true,
      stopPaths: [
        'content_attributes.translations',
        'content_attributes.whatsapp_flow_response',
      ],
    })
  );
});

const { isDark } = useDarkMode();
const { currentCanvasId, currentCanvasColorId } = useChatCanvas();
const panelStyle = computed(() =>
  chatPanelStyle(
    isDark.value,
    currentCanvasId.value,
    currentCanvasColorId.value
  )
);

// Cache for fetched reply messages to avoid duplicate API calls
const fetchedReplyMessages = reactive(new Map());

/**
 * Fetches a specific message from the API by trying to get messages around it
 * @param {number} messageId - The ID of the message to fetch
 * @param {number} conversationId - The ID of the conversation
 * @returns {Promise<Object|null>} - The fetched message or null if not found/error
 */
const fetchReplyMessage = async (messageId, conversationId) => {
  // Return cached result if already fetched
  if (fetchedReplyMessages.has(messageId)) {
    return fetchedReplyMessages.get(messageId);
  }

  try {
    const response = await MessageApi.getPreviousMessages({
      conversationId,
      before: messageId + 100,
      after: messageId - 100,
    });

    const messages = response.data?.payload || [];
    const targetMessage = messages.find(msg => msg.id === messageId);

    if (targetMessage) {
      const camelCaseMessage = useCamelCase(targetMessage);
      fetchedReplyMessages.set(messageId, camelCaseMessage);
      return camelCaseMessage;
    }

    // Cache null result to avoid repeated API calls
    fetchedReplyMessages.set(messageId, null);
    return null;
  } catch (error) {
    fetchedReplyMessages.set(messageId, null);
    return null;
  }
};

/**
 * Determines if a message should be grouped with the next message
 * @param {Number} index - Index of the current message
 * @param {Array} searchList - Array of messages to check
 * @returns {Boolean} - Whether the message should be grouped with next
 */
const shouldGroupWithNext = (index, searchList) => {
  const current = searchList[index];
  if (!searchList[index + 1]) return false;
  // Skip messages that draw no bubble; they must not take the timestamp
  // away from the last visible message of the group.
  const next = searchList
    .slice(index + 1)
    .find(message =>
      isMessageRenderable(
        message,
        Boolean(message?.contentAttributes?.referral)
      )
    );

  if (!next) return false;

  if (next.status === 'failed') return false;

  const nextSenderId = next.senderId ?? next.sender?.id;
  const currentSenderId = current.senderId ?? current.sender?.id;
  const hasSameSender = nextSenderId === currentSenderId;

  const nextMessageType = next.messageType;
  const currentMessageType = current.messageType;

  const areBothTemplates =
    nextMessageType === MESSAGE_TYPES.TEMPLATE &&
    currentMessageType === MESSAGE_TYPES.TEMPLATE;

  if (!hasSameSender || areBothTemplates) return false;
  if (
    (next.sender?.type ?? next.senderType) !==
    (current.sender?.type ?? current.senderType)
  )
    return false;

  if (currentMessageType !== nextMessageType) return false;
  if (Boolean(current.private) !== Boolean(next.private)) return false;

  // Check if messages are in the same minute by rounding down to nearest minute
  return Math.floor(next.createdAt / 60) === Math.floor(current.createdAt / 60);
};

/**
 * Gets the message that was replied to
 * @param {Object} parentMessage - The message containing the reply reference
 * @returns {Object|null} - The message being replied to, or null if not found
 */
const getInReplyToMessage = parentMessage => {
  if (!parentMessage) return null;

  const inReplyToMessageId =
    parentMessage.contentAttributes?.inReplyTo ??
    parentMessage.content_attributes?.in_reply_to;

  if (!inReplyToMessageId) return null;

  // Try to find in current messages first
  let replyMessage = props.messages?.find(msg => msg.id === inReplyToMessageId);

  // Then try store messages
  if (!replyMessage && currentChat.value?.messages) {
    replyMessage = currentChat.value.messages.find(
      msg => msg.id === inReplyToMessageId
    );
  }

  // Then check fetch cache
  if (!replyMessage && fetchedReplyMessages.has(inReplyToMessageId)) {
    replyMessage = fetchedReplyMessages.get(inReplyToMessageId);
  }

  // If still not found and we have conversation context, fetch it
  if (!replyMessage && currentChat.value?.id) {
    fetchReplyMessage(inReplyToMessageId, currentChat.value.id);
    return null; // Let UI handle loading state
  }

  return replyMessage ? useCamelCase(replyMessage) : null;
};
const timeline = computed(() => {
  const messages = allMessages.value.map(message => ({
    key: `message-${message.id}`,
    createdAt: message.createdAt,
    message,
  }));
  const campaigns = props.campaignHistory.map(recipient => ({
    key: `campaign-${recipient.id}`,
    createdAt: recipient.sent_at,
    recipient,
  }));
  return [...messages, ...campaigns].sort((a, b) => a.createdAt - b.createdAt);
});

const timelineMessages = computed(() =>
  timeline.value.map(entry => entry.message)
);

const onMessageClick = event => {
  const messageId = Number(
    event.target.closest?.('[data-message-id]')?.dataset.messageId
  );
  const message = allMessages.value.find(({ id }) => id === messageId);
  const linkMessage = event.target.closest?.('[data-reply-quote]')
    ? getInReplyToMessage(message)
    : message;
  if (linkMessage?.messageType !== MESSAGE_TYPES.INCOMING) return;
  unverifiedLinkPrompt.value.interceptClick(event);
};
</script>

<template>
  <ul
    ref="panel"
    v-overlay-scrollbar
    class="px-2"
    :style="panelStyle"
    @click.capture="onMessageClick"
    @auxclick.capture="onMessageClick"
  >
    <slot name="beforeAll" />
    <li
      v-if="autoTranslateEnabled && translationProviderUnavailable"
      class="text-xs text-n-slate-11 py-2"
      role="status"
    >
      {{ $t('CONVERSATION_WORKFLOW.TRANSLATION.PROVIDER_UNAVAILABLE') }}
    </li>
    <template v-for="(entry, index) in timeline" :key="entry.key">
      <slot
        v-if="firstUnreadId && entry.message?.id === firstUnreadId"
        name="unreadBadge"
      />
      <CampaignMessage v-if="entry.recipient" :recipient="entry.recipient" />
      <Message
        v-else
        v-bind="entry.message"
        :is-email-inbox="isAnEmailChannel"
        :in-reply-to="getInReplyToMessage(entry.message)"
        :group-with-next="shouldGroupWithNext(index, timelineMessages)"
        :inbox-supports-reply-to="inboxSupportsReplyTo"
        :current-user-id="currentUserId"
        data-clarity-mask="True"
        @retry="emit('retry', entry.message)"
      />
    </template>
    <slot name="after" />
    <UnverifiedLinkPrompt ref="unverifiedLinkPrompt" />
  </ul>
</template>
