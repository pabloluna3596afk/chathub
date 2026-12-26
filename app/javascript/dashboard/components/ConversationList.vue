<script setup>
import { ref, computed, provide } from 'vue';
import { Virtualizer } from 'virtua/vue';
import { useBreakpoints } from '@vueuse/core';
import OverlayScrollArea from 'dashboard/components-next/OverlayScrollArea.vue';
import { useChatListKeyboardEvents } from 'dashboard/composables/chatlist/useChatListKeyboardEvents';
import { useFileDragAutoScroll } from 'dashboard/composables/useFileDragAutoScroll';
import { useConversationHoverPreview } from 'dashboard/composables/useConversationHoverPreview';
import { useMapGetter } from 'dashboard/composables/store';
import ConversationHoverPreview from 'next/Conversation/ConversationCard/ConversationHoverPreview.vue';
import ConversationItem from './ConversationItem.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import IntersectionObserver from 'dashboard/components/IntersectionObserver.vue';

import wootConstants from 'dashboard/constants/globals';

const props = defineProps({
  conversationList: { type: Array, default: () => [] },
  isLoading: { type: Boolean, default: false },
  showEndOfListMessage: { type: Boolean, default: false },
  label: { type: String, default: '' },
  teamId: { type: [String, Number], default: 0 },
  foldersId: { type: [String, Number], default: 0 },
  conversationType: { type: String, default: '' },
  showAssignee: { type: Boolean, default: false },
  isOnExpandedLayout: { type: Boolean, default: false },
});

const emit = defineEmits(['loadMore']);

const conversationListRef = ref(null);
const { onFileDragOver, onFileDragLeave, stopFileDragScroll } =
  useFileDragAutoScroll(conversationListRef);
const virtualListRef = ref(null);
const isContextMenuOpen = ref(false);
const selectedConversations = useMapGetter(
  'bulkActions/getSelectedConversationIds'
);
const previewDisabled = computed(() => selectedConversations.value.length > 0);
const preview = useConversationHoverPreview(
  conversationListRef,
  computed(() => props.conversationList),
  previewDisabled
);
const {
  conversation: previewConversation,
  messages: previewMessages,
  row: previewRow,
  referenceNode,
  mode: previewMode,
} = preview;
provide('conversationPreview', preview);

provide('contextMenuElementTarget', virtualListRef);

const breakpoints = useBreakpoints({
  lg: wootConstants.LARGE_SCREEN_BREAKPOINT,
});
const isLgScreen = breakpoints.greaterOrEqual('lg');
const showExpandedCards = computed(
  () => props.isOnExpandedLayout && isLgScreen.value
);

useChatListKeyboardEvents(conversationListRef);

const intersectionObserverOptions = computed(() => ({
  root: conversationListRef.value,
  rootMargin: '100px 0px 100px 0px',
}));

const onContextMenuToggle = state => {
  isContextMenuOpen.value = state;
  if (state && previewMode.value !== 'touch') preview.hide();
};

const loadMoreConversations = () => {
  emit('loadMore');
};

provide('toggleContextMenu', onContextMenuToggle);

defineExpose({ conversationListRef });
</script>

<template>
  <div
    class="relative flex min-h-0 flex-1 flex-col"
    :class="{
      '[@media(any-hover:hover)_and_(any-pointer:fine)]:me-[22.25rem]':
        showExpandedCards,
    }"
  >
    <div
      ref="conversationListRef"
      class="no-scrollbar min-h-0 flex-1 overflow-y-auto conversations-list"
      :class="{ '!overflow-hidden': isContextMenuOpen }"
      @dragover="onFileDragOver"
      @dragleave="onFileDragLeave"
      @drop="stopFileDragScroll"
      @dragend="stopFileDragScroll"
    >
      <Virtualizer
        ref="virtualListRef"
        v-slot="{ item }"
        :data="conversationList"
        class="[&>div:has(+_div_.active)>*]:!border-n-surface-1 [&>div:has(+_div_.selected)>*]:!border-n-surface-1"
      >
        <ConversationItem
          :source="item"
          :label="label"
          :team-id="teamId"
          :folders-id="foldersId"
          :conversation-type="conversationType"
          :show-assignee="showAssignee"
          :show-expanded="showExpandedCards"
        />
      </Virtualizer>
      <div v-if="isLoading" class="flex justify-center my-4">
        <Spinner class="text-n-brand" />
      </div>
      <p
        v-else-if="showEndOfListMessage"
        class="p-4 text-center text-n-slate-11"
      >
        {{ $t('CHAT_LIST.EOF') }}
      </p>
      <IntersectionObserver
        v-else
        :options="intersectionObserverOptions"
        @observed="loadMoreConversations"
      />
      <ConversationHoverPreview
        v-if="
          previewRow &&
          previewConversation &&
          previewMode === 'desktop' &&
          !isContextMenuOpen
        "
        :conversation="previewConversation"
        :messages="previewMessages"
        :reference-node="referenceNode"
      />
    </div>
    <OverlayScrollArea :target="conversationListRef" />
  </div>
</template>
