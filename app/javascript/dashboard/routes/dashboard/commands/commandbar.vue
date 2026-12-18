<script setup>
import { CommandBar, useCommandBar } from '@chatwoot/jumpbar';
import { useKeyboardEvents } from 'dashboard/composables/useKeyboardEvents';
import { ref, toRef, computed, watch, onBeforeUnmount } from 'vue';
import { useStore } from 'dashboard/composables/store';
import { useTrack } from 'dashboard/composables';
import { useI18n } from 'vue-i18n';
import { useLocale } from 'shared/composables/useLocale';
import { useAppearanceHotKeys } from 'dashboard/composables/commands/useAppearanceHotKeys';
import { useInboxHotKeys } from 'dashboard/composables/commands/useInboxHotKeys';
import { useGoToCommandHotKeys } from 'dashboard/composables/commands/useGoToCommandHotKeys';
import { useBulkActionsHotKeys } from 'dashboard/composables/commands/useBulkActionsHotKeys';
import { useConversationHotKeys } from 'dashboard/composables/commands/useConversationHotKeys';
import { useMacroHotKeys } from 'dashboard/composables/commands/useMacroHotKeys';
import ConversationResolveAttributesModal from 'dashboard/components-next/ConversationWorkflow/ConversationResolveAttributesModal.vue';
import wootConstants from 'dashboard/constants/globals';
import {
  GENERAL_EVENTS,
  SNOOZE_EVENTS,
} from 'dashboard/helper/AnalyticsHelper/events';
import { generateSnoozeSuggestions } from 'dashboard/helper/snoozeHelpers';
import { ICON_SNOOZE_CONVERSATION } from 'dashboard/helper/commandbar/icons';
import {
  CMD_SNOOZE_CONVERSATION,
  CMD_SNOOZE_NOTIFICATION,
  CMD_BULK_ACTION_SNOOZE_CONVERSATION,
} from 'dashboard/helper/commandbar/events';
import { emitter } from 'shared/helpers/mitt';

const props = defineProps({
  isPaywalled: {
    type: Boolean,
    default: false,
  },
});

const store = useStore();
const { t, tm } = useI18n();
const { resolvedLocale } = useLocale();

const bar = useCommandBar();
const resolveAttributesModalRef = ref(null);

let keepContextMenuChat = false;

const { goToAppearanceHotKeys } = useAppearanceHotKeys();
const { inboxHotKeys } = useInboxHotKeys();
const { goToCommandHotKeys } = useGoToCommandHotKeys(
  toRef(props, 'isPaywalled')
);
const { bulkActionsHotKeys } = useBulkActionsHotKeys();
const { conversationHotKeys } = useConversationHotKeys();
const {
  macroHotKeys,
  pendingAttributes,
  submitPendingAttributes,
  dismissPendingAttributes,
} = useMacroHotKeys();

watch(pendingAttributes, pending => {
  if (pending) {
    resolveAttributesModalRef.value?.open(
      pending.missing,
      pending.customAttributes
    );
  }
});

const SNOOZE_PARENT_IDS = [
  'snooze_conversation',
  'snooze_notification',
  'bulk_action_snooze_conversation',
];
const DYNAMIC_SNOOZE_PREFIX = 'dynamic_snooze_';

const CUSTOM_SNOOZE = wootConstants.SNOOZE_OPTIONS.UNTIL_CUSTOM_TIME;

const dynamicSnoozeActions = ref([]);
const currentCommandRoot = computed(() => bar.page.value?.id);

const placeholder = computed(() =>
  SNOOZE_PARENT_IDS.includes(currentCommandRoot.value)
    ? t('COMMAND_BAR.SNOOZE_PLACEHOLDER')
    : t('COMMAND_BAR.SEARCH_PLACEHOLDER')
);

const SNOOZE_PRESET_IDS = new Set(Object.values(wootConstants.SNOOZE_OPTIONS));

const hotKeys = computed(() => {
  if (props.isPaywalled) {
    return [...goToAppearanceHotKeys.value, ...goToCommandHotKeys.value];
  }

  const allActions = [
    ...dynamicSnoozeActions.value,
    ...inboxHotKeys.value,
    ...goToCommandHotKeys.value,
    ...goToAppearanceHotKeys.value,
    ...bulkActionsHotKeys.value,
    ...conversationHotKeys.value,
    ...macroHotKeys.value,
  ];
  // When dynamic NLP snooze suggestions exist, hide all preset snooze actions to avoid duplication
  if (!dynamicSnoozeActions.value.length) return allActions;
  return allActions.filter(
    a => !SNOOZE_PRESET_IDS.has(a.id) || !SNOOZE_PARENT_IDS.includes(a.parent)
  );
});

const SNOOZE_EVENT_MAP = {
  snooze_conversation: CMD_SNOOZE_CONVERSATION,
  snooze_notification: CMD_SNOOZE_NOTIFICATION,
  bulk_action_snooze_conversation: CMD_BULK_ACTION_SNOOZE_CONVERSATION,
};

const SNOOZE_SECTION_MAP = {
  snooze_conversation: 'COMMAND_BAR.SECTIONS.SNOOZE_CONVERSATION',
  snooze_notification: 'COMMAND_BAR.SECTIONS.SNOOZE_NOTIFICATION',
  bulk_action_snooze_conversation: 'COMMAND_BAR.SECTIONS.BULK_ACTIONS',
};

const snoozeTranslations = computed(() => {
  const raw = tm('SNOOZE_PARSER');
  if (!raw || typeof raw !== 'object') return {};
  return JSON.parse(JSON.stringify(raw));
});

const buildDynamicSnoozeActions = (search, parentId) => {
  const suggestions = generateSnoozeSuggestions(search, new Date(), {
    translations: snoozeTranslations.value,
    locale: resolvedLocale.value,
  });
  if (!suggestions.length) return [];

  const busEvent = SNOOZE_EVENT_MAP[parentId];
  const section = t(SNOOZE_SECTION_MAP[parentId]);

  return suggestions.map((parsed, index) => ({
    id: `${DYNAMIC_SNOOZE_PREFIX}${index}`,
    title:
      parsed.label !== parsed.formattedDate
        ? `${parsed.label} - ${parsed.formattedDate}`
        : parsed.formattedDate,
    parent: parentId,
    section,
    icon: ICON_SNOOZE_CONVERSATION,
    keywords: search,
    handler: () => {
      emitter.emit(busEvent, parsed.resolve());
      useTrack(SNOOZE_EVENTS.NLP_SNOOZE_APPLIED, { label: parsed.label });
    },
  }));
};

const commands = computed(() =>
  hotKeys.value.map(action => ({
    id: action.parent ? `${action.parent}:${action.id}` : action.id,
    title: action.title,
    section: action.section,
    icon: action.icon,
    parent: action.parent,
    page: Boolean(action.children?.length),
    keywords: action.keywords ? [action.keywords] : [],
    run: action.handler ? () => action.handler(action) : undefined,
  }))
);

bar.configure({
  onSelect: item => {
    keepContextMenuChat =
      item.parent === 'snooze_conversation' ||
      item.id.endsWith(`:${CUSTOM_SNOOZE}`);
    useTrack(GENERAL_EVENTS.COMMAND_BAR, {
      section: item.section,
      action: item.title,
    });
  },
  onClose: () => {
    if (!keepContextMenuChat) {
      store.dispatch('setContextMenuChatId', null);
    }
    keepContextMenuChat = false;
    dynamicSnoozeActions.value = [];
  },
});

const unregister = bar.register({
  id: 'dashboard',
  commands: () => commands.value,
});
onBeforeUnmount(() => {
  bar.close();
  unregister();
});

watch(commands, () => {
  if (bar.isOpen.value) bar.setQuery(bar.query.value);
});

watch([bar.query, currentCommandRoot], ([query, parent]) => {
  const search = query.trim();
  dynamicSnoozeActions.value =
    search && SNOOZE_PARENT_IDS.includes(parent)
      ? buildDynamicSnoozeActions(search, parent)
      : [];
});

useKeyboardEvents({
  '$mod+KeyK': {
    action: event => {
      event.preventDefault();
      bar.toggle();
    },
    allowOnFocusedInput: true,
  },
});
</script>

<template>
  <CommandBar
    :placeholder="placeholder"
    :empty-text="t('COMMAND_BAR.EMPTY', { query: bar.query.value })"
  />
  <ConversationResolveAttributesModal
    ref="resolveAttributesModalRef"
    @submit="submitPendingAttributes"
    @close="dismissPendingAttributes"
  />
</template>
