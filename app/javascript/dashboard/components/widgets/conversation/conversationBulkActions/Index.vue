<script setup>
import { ref, computed, onMounted, onUnmounted, useAttrs, provide } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMapGetter } from 'dashboard/composables/store.js';
import { getUnixTime } from 'date-fns';
import { findSnoozeTime } from 'dashboard/helper/snoozeHelpers';
import { emitter } from 'shared/helpers/mitt';
import { useBulkActions } from 'dashboard/composables/chatlist/useBulkActions.js';
import wootConstants from 'dashboard/constants/globals';
import {
  CMD_BULK_ACTION_SNOOZE_CONVERSATION,
  CMD_BULK_ACTION_REOPEN_CONVERSATION,
  CMD_BULK_ACTION_RESOLVE_CONVERSATION,
} from 'dashboard/helper/commandbar/events';

import { CHAT_ACTION_TOOLTIP_CLASS } from 'dashboard/helper/chatActionTooltip';
import { BULK_ACTION_BUTTON_CLASS } from 'dashboard/helper/bulkActionStyles';
import NextButton from 'dashboard/components-next/button/Button.vue';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import BulkAgentActions from './BulkAgentActions.vue';
import BulkLabelActions from './BulkLabelActions.vue';
import BulkTeamActions from './BulkTeamActions.vue';
import CustomSnoozeModal from 'dashboard/components/CustomSnoozeModal.vue';

const props = defineProps({
  loadedCount: { type: Number, default: 0 },
  conversations: {
    type: Array,
    default: () => [],
  },
  allConversationsSelected: {
    type: Boolean,
    default: false,
  },
  selectedInboxes: {
    type: Array,
    default: () => [],
  },
  showOpenAction: {
    type: Boolean,
    default: false,
  },
  showResolvedAction: {
    type: Boolean,
    default: false,
  },
  showSnoozedAction: {
    type: Boolean,
    default: false,
  },
});

const emit = defineEmits(['selectAllConversations']);

defineOptions({
  inheritAttrs: false,
});

const attrs = useAttrs();
const { t } = useI18n();

const {
  selectedConversations,
  onAssignAgent,
  onAssignLabels,
  onRemoveLabels,
  onAssignContactLabels,
  onRemoveContactLabels,
  onAssignTeamsForBulk: onAssignTeam,
  onUpdateConversations,
} = useBulkActions();

const getConversationById = useMapGetter('getConversationById');
const uiFlags = useMapGetter('bulkActions/getUIFlags');
const results = useMapGetter('bulkActions/getResults');
provide('compactConversationBulkActions', true);

const appliedLabelsForSelection = computed(() => {
  const applied = new Set();
  selectedConversations.value.forEach(id => {
    const conversation = getConversationById.value(id);
    (conversation?.labels || []).forEach(label => applied.add(label));
  });
  return Array.from(applied);
});

const selectedLabel = computed(() =>
  t('BULK_ACTION.SELECTED_COUNT', props.conversations.length, {
    named: { count: props.conversations.length },
  })
);

const showCustomTimeSnoozeModal = ref(false);

function onCmdSnoozeConversation(snoozeType) {
  if (snoozeType === wootConstants.SNOOZE_OPTIONS.UNTIL_CUSTOM_TIME) {
    showCustomTimeSnoozeModal.value = true;
  } else if (typeof snoozeType === 'number') {
    onUpdateConversations('snoozed', snoozeType);
  } else {
    onUpdateConversations('snoozed', findSnoozeTime(snoozeType) || null);
  }
}

function onCmdReopenConversation() {
  onUpdateConversations('open', null);
}

function onCmdResolveConversation() {
  onUpdateConversations('resolved', null);
}

function customSnoozeTime(customSnoozedTime) {
  showCustomTimeSnoozeModal.value = false;
  if (customSnoozedTime) {
    onUpdateConversations('snoozed', getUnixTime(customSnoozedTime));
  }
}

function hideCustomSnoozeModal() {
  showCustomTimeSnoozeModal.value = false;
}

// Computed property with getter/setter to enable v-model usage
const allSelected = computed({
  get: () => props.allConversationsSelected,
  set: value => {
    emit('selectAllConversations', value);
  },
});

onMounted(() => {
  emitter.on(CMD_BULK_ACTION_SNOOZE_CONVERSATION, onCmdSnoozeConversation);
  emitter.on(CMD_BULK_ACTION_REOPEN_CONVERSATION, onCmdReopenConversation);
  emitter.on(CMD_BULK_ACTION_RESOLVE_CONVERSATION, onCmdResolveConversation);
});

onUnmounted(() => {
  emitter.off(CMD_BULK_ACTION_SNOOZE_CONVERSATION, onCmdSnoozeConversation);
  emitter.off(CMD_BULK_ACTION_REOPEN_CONVERSATION, onCmdReopenConversation);
  emitter.off(CMD_BULK_ACTION_RESOLVE_CONVERSATION, onCmdResolveConversation);
});
</script>

<template>
  <section
    v-if="conversations.length || results.length"
    v-bind="attrs"
    class="min-w-0 max-w-[100vw] overflow-hidden shrink-0 border-b border-n-weak bg-n-surface-1 px-3 py-2 text-n-slate-12"
    :aria-label="$t('BULK_ACTION.ACTIONS')"
    :aria-busy="uiFlags.isUpdating"
  >
    <template v-if="conversations.length">
      <div class="flex items-center justify-between gap-2">
        <label
          class="flex items-center gap-2 min-w-0 min-h-6 [@media(hover:none)]:min-h-11 text-sm font-medium cursor-pointer"
        >
          <Checkbox
            v-model="allSelected"
            :disabled="uiFlags.isUpdating"
            :indeterminate="!allConversationsSelected"
            :aria-label="
              $t('BULK_ACTION.SELECT_LOADED', { count: loadedCount })
            "
          />
          <span class="truncate">{{ selectedLabel }}</span>
        </label>
        <NextButton
          v-tooltip="{
            content: $t('BULK_ACTION.CLEAR_SELECTION'),
            popperClass: CHAT_ACTION_TOOLTIP_CLASS,
          }"
          intent="tertiary"
          size="xs"
          icon="i-lucide-x"
          :class="BULK_ACTION_BUTTON_CLASS"
          :aria-label="$t('BULK_ACTION.CLEAR_SELECTION')"
          :disabled="uiFlags.isUpdating"
          @click="allSelected = false"
        />
      </div>
      <fieldset
        :disabled="uiFlags.isUpdating"
        class="flex flex-wrap items-center gap-x-2 gap-y-1 min-w-0 mt-1 disabled:opacity-60"
      >
        <div class="flex flex-wrap items-center gap-0.5 min-w-0 max-w-full">
          <NextButton
            v-if="!showResolvedAction"
            v-tooltip="{
              content: $t('CONVERSATION.HEADER.RESOLVE_ACTION'),
              popperClass: CHAT_ACTION_TOOLTIP_CLASS,
            }"
            intent="tertiary"
            size="xs"
            icon="i-lucide-check"
            :class="BULK_ACTION_BUTTON_CLASS"
            :aria-label="$t('CONVERSATION.HEADER.RESOLVE_ACTION')"
            @click="onCmdResolveConversation"
          />
          <NextButton
            v-if="!showOpenAction"
            v-tooltip="{
              content: $t('CONVERSATION.HEADER.REOPEN_ACTION'),
              popperClass: CHAT_ACTION_TOOLTIP_CLASS,
            }"
            intent="tertiary"
            size="xs"
            icon="i-lucide-undo-2"
            :class="BULK_ACTION_BUTTON_CLASS"
            :aria-label="$t('CONVERSATION.HEADER.REOPEN_ACTION')"
            @click="onCmdReopenConversation"
          />
          <NextButton
            v-if="!showSnoozedAction"
            v-tooltip="{
              content: $t('BULK_ACTION.UPDATE.SNOOZE_UNTIL'),
              popperClass: CHAT_ACTION_TOOLTIP_CLASS,
            }"
            intent="tertiary"
            size="xs"
            icon="i-lucide-alarm-clock"
            :class="BULK_ACTION_BUTTON_CLASS"
            :aria-label="$t('BULK_ACTION.UPDATE.SNOOZE_UNTIL')"
            @click="
              onCmdSnoozeConversation(
                wootConstants.SNOOZE_OPTIONS.UNTIL_CUSTOM_TIME
              )
            "
          />
        </div>
        <div
          class="flex flex-wrap items-center gap-0.5 min-w-0 max-w-full border-s border-n-weak ps-2"
        >
          <BulkAgentActions
            :selected-inboxes="selectedInboxes"
            :conversation-count="conversations.length"
            @select="onAssignAgent"
          />
          <BulkTeamActions
            :conversation-count="conversations.length"
            @select="onAssignTeam"
          />
        </div>
        <div
          class="flex flex-wrap items-center gap-0.5 min-w-0 max-w-full border-s border-n-weak ps-2"
        >
          <BulkLabelActions
            placement="bottom"
            :disabled="uiFlags.isUpdating"
            @assign="onAssignLabels"
          />
          <BulkLabelActions
            placement="bottom"
            action="remove"
            :disabled="uiFlags.isUpdating"
            :applied-labels="appliedLabelsForSelection"
            @remove="onRemoveLabels"
          />
          <BulkLabelActions
            placement="bottom"
            type="contact"
            :disabled="uiFlags.isUpdating"
            :show-button-label="false"
            @assign="onAssignContactLabels"
          />
          <BulkLabelActions
            placement="bottom"
            type="contact"
            action="remove"
            :disabled="uiFlags.isUpdating"
            :show-button-label="false"
            @remove="onRemoveContactLabels"
          />
        </div>
      </fieldset>
      <div
        class="flex min-w-0 items-center justify-between gap-2 mt-1 text-xs leading-4 text-n-slate-11 whitespace-nowrap"
      >
        <button
          type="button"
          class="min-w-0 flex-1 basis-0 !p-0 !text-xs !leading-4 [@media(hover:none)]:min-h-11 truncate text-start ui-link focus-visible:ring-2 focus-visible:ring-n-brand disabled:opacity-50"
          :disabled="uiFlags.isUpdating"
          :aria-label="$t('BULK_ACTION.SELECT_LOADED', { count: loadedCount })"
          @click="allSelected = true"
        >
          {{ $t('BULK_ACTION.SELECT_LOADED_COMPACT', { count: loadedCount }) }}
        </button>
        <span
          v-tooltip="{
            content: $t('BULK_ACTION.LOADED_SCOPE', {
              selected: conversations.length,
              count: loadedCount,
            }),
            popperClass: CHAT_ACTION_TOOLTIP_CLASS,
          }"
          tabindex="0"
          class="shrink-0 focus-visible:ring-2 focus-visible:ring-n-brand"
          :aria-label="
            $t('BULK_ACTION.LOADED_SCOPE', {
              selected: conversations.length,
              count: loadedCount,
            })
          "
          >{{
            $t('BULK_ACTION.LOADED_SCOPE_COMPACT', {
              selected: conversations.length,
              count: loadedCount,
            })
          }}</span
        >
      </div>
    </template>
    <details v-if="results.length" class="mt-2 text-xs" aria-live="polite">
      <summary
        class="cursor-pointer focus-visible:ring-2 focus-visible:ring-n-brand"
      >
        {{ $t('BULK_ACTION.RESULTS') }}
      </summary>
      <ul v-overlay-scrollbar class="mt-2 max-h-32 overflow-y-auto">
        <li v-for="result in results" :key="result.id" class="py-1">
          #{{ result.id }}:
          {{ $t(`BULK_ACTION.RESULT_STATUS.${result.status}`) }}
        </li>
      </ul>
    </details>
  </section>
  <woot-modal
    v-model:show="showCustomTimeSnoozeModal"
    class="[&_.modal-container]:!rounded-2xl [&_.modal-container]:!shadow-lg [&_.modal-container]:!bg-n-solid-2 [@media(hover:none)]:[&_.modal-content>div:last-child>button]:!min-h-11"
    :on-close="hideCustomSnoozeModal"
  >
    <CustomSnoozeModal
      @close="hideCustomSnoozeModal"
      @choose-time="customSnoozeTime"
    />
  </woot-modal>
</template>
