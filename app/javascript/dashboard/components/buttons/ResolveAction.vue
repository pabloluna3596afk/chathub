<script setup>
import { computed, watch, onBeforeUnmount } from 'vue';
import {
  resolutionRequest,
  finishResolutionRequest,
} from 'dashboard/composables/useResolutionRequest';
import { useI18n } from 'vue-i18n';
import { useEmitter } from 'dashboard/composables/emitter';
import { useKeyboardEvents } from 'dashboard/composables/useKeyboardEvents';
import { useConversationStatusActions } from 'dashboard/composables/useConversationStatusActions';
import wootConstants from 'dashboard/constants/globals';
import { getDisplayStatus } from 'dashboard/helper/conversationHelper';
import {
  CMD_REOPEN_CONVERSATION,
  CMD_RESOLVE_CONVERSATION,
} from 'dashboard/helper/commandbar/events';

import Button from 'dashboard/components-next/button/Button.vue';
import ConversationResolveAttributesModal from 'dashboard/components-next/ConversationWorkflow/ConversationResolveAttributesModal.vue';

const props = defineProps({
  hideResolveButton: {
    type: Boolean,
    default: false,
  },
});

const { t } = useI18n();
const {
  currentChat,
  isLoading,
  resolveAttributesModalRef,
  attemptStatusChange,
  handleResolveWithAttributes,
  prepareResolutionRequest,
} = useConversationStatusActions();

let preparedIntent = null;
watch(
  [
    resolutionRequest,
    () => currentChat.value?.id,
    () => currentChat.value?.account_id,
  ],
  ([intent, id, accountId], previous = []) => {
    if (previous[1] && (id !== previous[1] || accountId !== previous[2])) {
      resolveAttributesModalRef.value?.close();
      finishResolutionRequest(false, preparedIntent);
      preparedIntent = null;
    }
    if (
      intent &&
      String(intent.conversationId) === String(id) &&
      String(intent.accountId) === String(accountId)
    ) {
      preparedIntent = intent;
      prepareResolutionRequest(intent);
    }
  },
  { immediate: true }
);
onBeforeUnmount(() => {
  finishResolutionRequest(false, preparedIntent);
});

// A conversation Captain attends reads as open: the agent can resolve it, there is nothing to reopen.
const isOpen = computed(
  () => getDisplayStatus(currentChat.value) === wootConstants.STATUS_TYPE.OPEN
);
const isResolved = computed(
  () =>
    getDisplayStatus(currentChat.value) === wootConstants.STATUS_TYPE.RESOLVED
);
const showOpenButton = computed(() => {
  const status = getDisplayStatus(currentChat.value);
  return (
    status === wootConstants.STATUS_TYPE.PENDING ||
    status === wootConstants.STATUS_TYPE.SNOOZED
  );
});

const getConversationParams = () => {
  const allConversations = document.querySelectorAll(
    '.conversations-list .conversation'
  );

  const activeConversation = document.querySelector(
    'div.conversations-list div.conversation.active'
  );
  const activeConversationIndex = [...allConversations].indexOf(
    activeConversation
  );
  const lastConversationIndex = allConversations.length - 1;

  return {
    all: allConversations,
    activeIndex: activeConversationIndex,
    lastIndex: lastConversationIndex,
  };
};

const onCmdOpenConversation = () => {
  attemptStatusChange(wootConstants.STATUS_TYPE.OPEN);
};

const onCmdResolveConversation = () => {
  return attemptStatusChange(wootConstants.STATUS_TYPE.RESOLVED);
};

const keyboardEvents = {
  'Alt+KeyE': {
    action: async event => {
      event.preventDefault();
      onCmdResolveConversation();
    },
  },
  '$mod+Alt+KeyE': {
    action: async event => {
      event.preventDefault();
      const { all, activeIndex, lastIndex } = getConversationParams();
      const resolved = await onCmdResolveConversation();

      if (!resolved) return;
      if (activeIndex < lastIndex) {
        all[activeIndex + 1].click();
      } else if (all.length > 1) {
        all[0].click();
        document.querySelector('.conversations-list').scrollTop = 0;
      }
    },
  },
};

useKeyboardEvents(keyboardEvents);

useEmitter(CMD_REOPEN_CONVERSATION, onCmdOpenConversation);
useEmitter(CMD_RESOLVE_CONVERSATION, onCmdResolveConversation);

defineExpose({ isOpen, isLoading, resolve: onCmdResolveConversation });
</script>

<template>
  <div class="flex relative justify-end items-center resolve-actions">
    <Button
      v-if="isOpen"
      data-resolve-button-measure
      :label="t('CONVERSATION.HEADER.RESOLVE_ACTION')"
      size="sm"
      color="slate"
      no-animation
      class="shrink-0 whitespace-nowrap"
      :class="{
        'absolute invisible pointer-events-none': props.hideResolveButton,
      }"
      :aria-hidden="props.hideResolveButton || undefined"
      :tabindex="props.hideResolveButton ? -1 : undefined"
      :is-loading="isLoading"
      @click="onCmdResolveConversation"
    />
    <Button
      v-else-if="isResolved"
      :label="t('CONVERSATION.HEADER.REOPEN_ACTION')"
      size="sm"
      color="slate"
      no-animation
      :is-loading="isLoading"
      @click="onCmdOpenConversation"
    />
    <Button
      v-else-if="showOpenButton"
      :label="t('CONVERSATION.HEADER.OPEN_ACTION')"
      size="sm"
      color="slate"
      no-animation
      class="rounded-lg shadow"
      :is-loading="isLoading"
      @click="onCmdOpenConversation"
    />
    <ConversationResolveAttributesModal
      ref="resolveAttributesModalRef"
      :conversation-id="currentChat?.id"
      @submit="handleResolveWithAttributes"
    />
  </div>
</template>
