<script setup>
import { ref, computed, onMounted, onUnmounted, useAttrs } from 'vue';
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
const showMore = ref(false);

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
    class="shrink-0 border-b border-n-weak bg-n-blue-2 p-3 text-n-slate-12"
    :aria-label="$t('BULK_ACTION.ACTIONS')"
    :aria-busy="uiFlags.isUpdating"
  >
    <template v-if="conversations.length">
      <div class="flex items-center justify-between gap-2">
        <label
          class="flex items-center gap-2 min-w-0 text-sm font-medium cursor-pointer"
        >
          <Checkbox
            v-model="allSelected"
            :disabled="uiFlags.isUpdating"
            :indeterminate="!allConversationsSelected"
            :aria-label="
              $t('BULK_ACTION.SELECT_LOADED', { count: loadedCount })
            "
          />
          <span>{{ selectedLabel }}</span>
        </label>
        <NextButton
          intent="tertiary"
          icon="i-lucide-x"
          :aria-label="$t('BULK_ACTION.CLEAR_SELECTION')"
          :disabled="uiFlags.isUpdating"
          @click="allSelected = false"
        />
      </div>
      <button
        type="button"
        class="my-2 text-start text-xs text-n-slate-11 underline focus-visible:ring-2 focus-visible:ring-n-brand disabled:opacity-50"
        :disabled="uiFlags.isUpdating"
        @click="allSelected = true"
      >
        {{ $t('BULK_ACTION.SELECT_LOADED', { count: loadedCount }) }}
      </button>
      <p class="text-xs text-n-slate-11 mb-2">
        {{
          $t('BULK_ACTION.LOADED_SCOPE', {
            selected: conversations.length,
            count: loadedCount,
          })
        }}
      </p>
      <fieldset
        :disabled="uiFlags.isUpdating"
        class="flex flex-wrap gap-1 min-w-0 disabled:opacity-60"
      >
        <NextButton
          v-if="!showResolvedAction"
          intent="secondary"
          size="sm"
          :label="$t('CONVERSATION.HEADER.RESOLVE_ACTION')"
          @click="onCmdResolveConversation"
        />
        <NextButton
          intent="secondary"
          icon="i-lucide-ellipsis"
          class="md:hidden"
          :label="$t('BULK_ACTION.MORE')"
          :aria-expanded="showMore"
          @click="showMore = !showMore"
        />
        <div
          class="flex-wrap gap-1 md:!flex"
          :class="showMore ? 'flex' : 'hidden'"
        >
          <NextButton
            v-if="!showOpenAction"
            intent="secondary"
            size="sm"
            :label="$t('CONVERSATION.HEADER.REOPEN_ACTION')"
            @click="onCmdReopenConversation"
          />
          <BulkAgentActions
            :selected-inboxes="selectedInboxes"
            :conversation-count="conversations.length"
            @select="onAssignAgent"
          />
          <BulkTeamActions
            :conversation-count="conversations.length"
            @select="onAssignTeam"
          />
          <BulkLabelActions placement="bottom" @assign="onAssignLabels" />
          <BulkLabelActions
            placement="bottom"
            action="remove"
            :applied-labels="appliedLabelsForSelection"
            @remove="onRemoveLabels"
          />
          <NextButton
            v-if="!showSnoozedAction"
            intent="secondary"
            size="sm"
            :label="$t('BULK_ACTION.UPDATE.SNOOZE_UNTIL')"
            @click="
              onCmdSnoozeConversation(
                wootConstants.SNOOZE_OPTIONS.UNTIL_CUSTOM_TIME
              )
            "
          />
          <BulkLabelActions
            placement="bottom"
            type="contact"
            :show-button-label="false"
            @assign="onAssignContactLabels"
          />
          <BulkLabelActions
            placement="bottom"
            type="contact"
            action="remove"
            :show-button-label="false"
            @remove="onRemoveContactLabels"
          />
        </div>
      </fieldset>
    </template>
    <details v-if="results.length" class="mt-2 text-xs" aria-live="polite">
      <summary
        class="cursor-pointer focus-visible:ring-2 focus-visible:ring-n-brand"
      >
        {{ $t('BULK_ACTION.RESULTS') }}
      </summary>
      <ul class="mt-2 max-h-32 overflow-y-auto">
        <li v-for="result in results" :key="result.id" class="py-1">
          #{{ result.id }}:
          {{ $t(`BULK_ACTION.RESULT_STATUS.${result.status}`) }}
        </li>
      </ul>
    </details>
  </section>
  <woot-modal
    v-model:show="showCustomTimeSnoozeModal"
    :on-close="hideCustomSnoozeModal"
  >
    <CustomSnoozeModal
      @close="hideCustomSnoozeModal"
      @choose-time="customSnoozeTime"
    />
  </woot-modal>
</template>
