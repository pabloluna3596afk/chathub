<script setup>
import { computed, ref, watch, inject } from 'vue';
import { useRouter } from 'vue-router';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { frontendURL, conversationUrl } from 'dashboard/helper/URLHelper';
import ConversationCard from './widgets/conversation/ConversationCard.vue';
import ConversationCardExpanded from 'dashboard/components-next/Conversation/ConversationCard/ConversationCardExpanded.vue';
import ContextMenu from 'dashboard/components/ui/ContextMenu.vue';
import ConversationContextMenu from './widgets/conversation/contextMenu/Index.vue';
import { useConversationRowFileDrop } from 'dashboard/composables/useConversationRowFileDrop';
import ConversationRowActions from 'next/Conversation/ConversationCard/ConversationRowActions.vue';
import ConversationPreviewCard from 'next/Conversation/ConversationCard/ConversationPreviewCard.vue';
import { useConversationLongPress } from 'dashboard/composables/useConversationLongPress';

const props = defineProps({
  source: { type: Object, required: true },
  teamId: { type: [String, Number], default: 0 },
  label: { type: String, default: '' },
  conversationType: { type: String, default: '' },
  foldersId: { type: [String, Number], default: 0 },
  showAssignee: { type: Boolean, default: false },
  showExpanded: { type: Boolean, default: false },
});

const router = useRouter();
const store = useStore();

const selectConversation = inject('selectConversation');
const deSelectConversation = inject('deSelectConversation');
const assignAgent = inject('assignAgent');
const assignTeam = inject('assignTeam');
const assignLabels = inject('assignLabels');
const removeLabels = inject('removeLabels');
const updateConversationStatus = inject('updateConversationStatus');
const toggleContextMenu = inject('toggleContextMenu');
const markAsUnread = inject('markAsUnread');
const markAsRead = inject('markAsRead');
const assignPriority = inject('assignPriority');
const isConversationSelected = inject('isConversationSelected');
const deleteConversation = inject('deleteConversation');

// --- Context menu state (shared by both layouts) ---
const showContextMenu = ref(false);
const contextMenu = ref({ x: null, y: null });
let menuTrigger = null;
const bulkSelection = useMapGetter('bulkActions/getSelectedConversationIds');
const preview = inject('conversationPreview', null);
const touchPreviewOpen = ref(false);
const contextMenuRef = ref(null);
const longPress = useConversationLongPress(
  origin => {
    if (!preview) return;
    preview.showTouch(origin.target);
    touchPreviewOpen.value = true;
    toggleContextMenu(true);
    contextMenu.value = { x: origin.x, y: origin.y };
    showContextMenu.value = true;
    menuTrigger = origin.target;
  },
  () => bulkSelection.value.length > 0 || showContextMenu.value
);

// Reset context menu state when the row is recycled to a different conversation.
watch(
  () => props.source.id,
  (value, previous) => {
    longPress.cancel();
    if (preview?.conversation.value?.id === previous) preview.hide();
    touchPreviewOpen.value = false;
    if (showContextMenu.value) {
      toggleContextMenu(false);
    }
    showContextMenu.value = false;
    contextMenu.value = { x: null, y: null };
  }
);

const currentChat = useMapGetter('getSelectedChat');
const inboxesList = useMapGetter('inboxes/getInboxes');
const activeInbox = useMapGetter('getSelectedInbox');
const accountId = useMapGetter('getCurrentAccountId');

const chatMetadata = computed(() => props.source.meta || {});
const assignee = computed(() => chatMetadata.value.assignee || {});
const senderId = computed(() => chatMetadata.value.sender?.id);

const currentContact = computed(() =>
  senderId.value ? store.getters['contacts/getContact'](senderId.value) : {}
);

const isActiveChat = computed(() => currentChat.value.id === props.source.id);

const inbox = computed(() => {
  const inboxId = props.source.inbox_id;
  return inboxId ? store.getters['inboxes/getInbox'](inboxId) : {};
});

const showInboxName = computed(
  () => !activeInbox.value && inboxesList.value.length > 1
);
const isInboxView = computed(() => !!activeInbox.value);
const showAssigneeForExpandedCard = computed(
  () => props.showExpanded || props.showAssignee
);

const conversationPath = computed(() =>
  frontendURL(
    conversationUrl({
      accountId: accountId.value,
      activeInbox: activeInbox.value,
      id: props.source.id,
      label: props.label,
      teamId: props.teamId,
      conversationType: props.conversationType,
      foldersId: props.foldersId,
    })
  )
);

const onCardClick = e => {
  const path = conversationPath.value;
  if (!path) return;

  if (e.metaKey || e.ctrlKey) {
    e.preventDefault();
    window.open(
      `${window.chatwootConfig.hostURL}${path}`,
      '_blank',
      'noopener,noreferrer'
    );
    return;
  }

  router.push({ path });
};

const {
  isFileDragOver,
  onFileDragOver,
  onFileDragLeave,
  onFileDrop,
  resetFileDrag,
} = useConversationRowFileDrop(
  computed(() => props.source.id),
  () => {
    if (router.currentRoute.value.path === conversationPath.value) {
      return undefined;
    }
    return router.push({ path: conversationPath.value });
  }
);

const onExpandedSelect = checked => {
  if (checked) {
    selectConversation(props.source.id, inbox.value.id);
  } else {
    deSelectConversation(props.source.id, inbox.value.id);
  }
};

const openContextMenu = e => {
  e.preventDefault();
  if (bulkSelection.value.length) return;
  menuTrigger = e.type === 'click' ? e.currentTarget : null;
  const bounds = menuTrigger?.getBoundingClientRect();
  toggleContextMenu(true);
  contextMenu.value.x = bounds ? bounds.left : e.clientX;
  contextMenu.value.y = bounds ? bounds.bottom : e.clientY;
  showContextMenu.value = true;
};

const closeContextMenu = () => {
  toggleContextMenu(false);
  showContextMenu.value = false;
  if (touchPreviewOpen.value) preview?.hide();
  touchPreviewOpen.value = false;
  contextMenu.value.x = null;
  contextMenu.value.y = null;
  if (menuTrigger?.isConnected) menuTrigger.focus({ preventScroll: true });
  menuTrigger = null;
};

const openTouchConversation = async event => {
  await contextMenuRef.value.close();
  onCardClick(event);
};
watch(
  () => preview?.row.value,
  value => {
    if (touchPreviewOpen.value && !value) closeContextMenu();
  }
);

const onUpdateConversation = (status, snoozedUntil) => {
  closeContextMenu();
  updateConversationStatus(props.source.id, status, snoozedUntil);
};

const onAssignAgent = agent => {
  assignAgent(agent, props.source.id);
  closeContextMenu();
};

const onAssignLabel = label => {
  assignLabels([label.title], [props.source.id]);
};

const onRemoveLabel = label => {
  removeLabels([label.title], [props.source.id]);
};

const onAssignTeam = team => {
  assignTeam(team, props.source.id);
  closeContextMenu();
};

const onMarkAsUnread = () => {
  markAsUnread(props.source.id);
  closeContextMenu();
};

const onMarkAsRead = () => {
  markAsRead(props.source.id);
  closeContextMenu();
};

const onAssignPriority = priority => {
  assignPriority(priority, props.source.id);
  closeContextMenu();
};

const onDeleteConversation = () => {
  deleteConversation(props.source.id);
  closeContextMenu();
};
</script>

<template>
  <div
    class="relative group [@media(pointer:coarse)]:select-none [@media(pointer:coarse)]:[-webkit-touch-callout:none]"
    role="link"
    tabindex="0"
    :data-file-drop-conversation="source.id"
    :data-conversation-preview-id="source.id"
    :class="{
      'ring-2 ring-inset ring-n-brand bg-n-brand/10 [&>div]:!bg-transparent':
        isFileDragOver,
    }"
    @keydown.enter.self="onCardClick"
    @pointerdown="longPress.onPointerDown"
    @pointermove="longPress.onPointerMove"
    @pointerleave="longPress.cancel"
    @contextmenu.capture="longPress.onContextMenu"
    @dragenter="onFileDragOver"
    @dragover="onFileDragOver"
    @dragleave="onFileDragLeave"
    @drop="onFileDrop"
    @dragend="resetFileDrag"
  >
    <!-- Expanded layout: wide screen + expanded setting -->
    <ConversationCardExpanded
      v-if="showExpanded"
      :chat="source"
      :current-contact="currentContact"
      :assignee="assignee"
      :inbox="inbox"
      :selected="isConversationSelected(source.id)"
      :is-active-chat="isActiveChat"
      :show-assignee="showAssigneeForExpandedCard"
      :show-inbox-name="showInboxName"
      :is-inbox-view="isInboxView"
      @select-conversation="onExpandedSelect"
      @de-select-conversation="onExpandedSelect"
      @click="onCardClick"
      @contextmenu="openContextMenu"
    >
      <template #actions>
        <ConversationRowActions
          :resolved="source.status === 'resolved'"
          :unread="source.unread_count > 0"
          :expanded="showContextMenu"
          :disabled="bulkSelection.length > 0"
          @status="
            onUpdateConversation(
              source.status === 'resolved' ? 'open' : 'resolved',
              null
            )
          "
          @read="source.unread_count > 0 ? onMarkAsRead() : onMarkAsUnread()"
          @menu="openContextMenu"
        />
      </template>
    </ConversationCardExpanded>

    <!-- Default (condensed) layout -->
    <ConversationCard
      v-else
      :chat="source"
      :current-contact="currentContact"
      :assignee="assignee"
      :inbox="inbox"
      :selected="isConversationSelected(source.id)"
      :is-active-chat="isActiveChat"
      :show-assignee="showAssignee"
      @click="onCardClick"
      @contextmenu="openContextMenu"
      @select-conversation="selectConversation"
      @de-select-conversation="deSelectConversation"
    >
      <template #actions>
        <ConversationRowActions
          :resolved="source.status === 'resolved'"
          :unread="source.unread_count > 0"
          :expanded="showContextMenu"
          :disabled="bulkSelection.length > 0"
          @status="
            onUpdateConversation(
              source.status === 'resolved' ? 'open' : 'resolved',
              null
            )
          "
          @read="source.unread_count > 0 ? onMarkAsRead() : onMarkAsUnread()"
          @menu="openContextMenu"
        />
      </template>
    </ConversationCard>

    <!-- Shared context menu for both layouts -->
    <ContextMenu
      v-if="showContextMenu"
      ref="contextMenuRef"
      :x="contextMenu.x"
      :y="contextMenu.y"
      :preview="touchPreviewOpen"
      :label="$t('CHAT_LIST.HOVER_PREVIEW.LABEL')"
      @close="closeContextMenu"
    >
      <template v-if="touchPreviewOpen" #preview>
        <div
          role="button"
          tabindex="0"
          :aria-label="
            $t('CHAT_LIST.HOVER_PREVIEW.OPEN', { name: currentContact.name })
          "
          aria-describedby="conversation-hover-preview"
          class="min-h-0 w-fit max-w-full rounded-xl outline-none focus-visible:ring-2 focus-visible:ring-n-brand"
          @click="openTouchConversation"
          @keydown.enter.prevent="openTouchConversation"
          @keydown.space.prevent="openTouchConversation"
        >
          <ConversationPreviewCard
            :conversation="source"
            :messages="preview.messages.value"
            touch
          />
        </div>
      </template>
      <ConversationContextMenu
        polished
        :status="source.status"
        :inbox-id="inbox.id"
        :priority="source.priority"
        :chat-id="source.id"
        :has-unread-messages="source.unread_count > 0"
        :conversation-labels="source.labels"
        :conversation-url="conversationPath"
        @update-conversation="onUpdateConversation"
        @assign-agent="onAssignAgent"
        @assign-label="onAssignLabel"
        @remove-label="onRemoveLabel"
        @assign-team="onAssignTeam"
        @mark-as-unread="onMarkAsUnread"
        @mark-as-read="onMarkAsRead"
        @assign-priority="onAssignPriority"
        @delete-conversation="onDeleteConversation"
        @close="closeContextMenu"
      />
    </ContextMenu>
  </div>
</template>
