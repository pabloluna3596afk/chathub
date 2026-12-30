<script setup>
import { computed } from 'vue';
import { useAccount } from 'dashboard/composables/useAccount';
import { buildCustomConversationSortOptions } from 'dashboard/helper/conversationSortOptions';
import {
  CHAT_ACTION_MENU_CLASS,
  CHAT_ACTION_MENU_ROW_CLASS,
  CHAT_ACTION_MENU_NEUTRAL_CLASS,
  CHAT_ACTION_MENU_SEPARATOR_CLASS,
} from 'dashboard/helper/chatActionMenu';
import { useI18n } from 'vue-i18n';
import { useUISettings } from 'dashboard/composables/useUISettings';
import { useEmitter } from 'dashboard/composables/emitter';
import { CMD_SWITCH_STATUS } from 'dashboard/helper/commandbar/events';
import { useMapGetter, useStore } from 'dashboard/composables/store.js';
import wootConstants from 'dashboard/constants/globals';
import SelectMenu from 'dashboard/components-next/selectmenu/SelectMenu.vue';
import NextButton from 'dashboard/components-next/button/Button.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import {
  DropdownContainer,
  DropdownItem,
} from 'dashboard/components-next/dropdown-menu/base';
import { provideDropdownTeleport } from 'dashboard/components-next/dropdown-menu/base/provider';

const props = defineProps({
  showStatusFilter: {
    type: Boolean,
    default: true,
  },
  // A view with its own status shows it here and leaves the saved one alone.
  viewStatus: { type: String, default: '' },
});

const emit = defineEmits(['changeFilter']);

const store = useStore();
const { t } = useI18n();
const { SORT_BY_TYPE } = wootConstants;
const { currentAccount } = useAccount();
const attributeDefinitions = useMapGetter('attributes/getAttributesByModel');

provideDropdownTeleport();

const { updateUISettings } = useUISettings();

const chatStatusFilter = useMapGetter('getChatStatusFilter');
const chatSortFilter = useMapGetter('getChatSortFilter');

const currentStatusFilter = computed(() => {
  return chatStatusFilter.value || wootConstants.STATUS_TYPE.OPEN;
});

const selectedStatus = computed(
  () => props.viewStatus || currentStatusFilter.value
);

const currentSortBy = computed(() => {
  return chatSortFilter.value || SORT_BY_TYPE.LAST_ACTIVITY_AT_DESC;
});

const chatStatusOptions = computed(() => [
  {
    label: t('CHAT_LIST.CHAT_STATUS_FILTER_ITEMS.open.TEXT'),
    value: 'open',
  },
  {
    label: t('CHAT_LIST.CHAT_STATUS_FILTER_ITEMS.resolved.TEXT'),
    value: 'resolved',
  },
  {
    label: t('CHAT_LIST.CHAT_STATUS_FILTER_ITEMS.pending.TEXT'),
    value: 'pending',
  },
  {
    label: t('CHAT_LIST.CHAT_STATUS_FILTER_ITEMS.snoozed.TEXT'),
    value: 'snoozed',
  },
  {
    label: t('CHAT_LIST.CHAT_STATUS_FILTER_ITEMS.all.TEXT'),
    value: 'all',
  },
]);

const allSortOptions = useMapGetter('getConversationSortOptions');
const sortOptions = computed(() =>
  allSortOptions.value.filter(
    value =>
      !value.startsWith('last_message_at_') ||
      currentAccount.value?.last_message_sort_ready
  )
);
const chatSortSections = computed(() => {
  const mostRecent = t('CHAT_LIST.SORT_MENU.ORDERS.MOST_RECENT');
  const leastRecent = t('CHAT_LIST.SORT_MENU.ORDERS.LEAST_RECENT');

  return [
    {
      title: t('CHAT_LIST.SORT_MENU.GROUPS.LAST_ACTIVITY'),
      icon: 'i-lucide-activity',
      options: [
        { label: mostRecent, value: SORT_BY_TYPE.LAST_ACTIVITY_AT_DESC },
        { label: leastRecent, value: SORT_BY_TYPE.LAST_ACTIVITY_AT_ASC },
      ],
    },
    {
      title: t('CHAT_LIST.SORT_MENU.GROUPS.LAST_MESSAGE'),
      icon: 'i-lucide-message-square',
      options: [
        { label: mostRecent, value: SORT_BY_TYPE.LAST_MESSAGE_AT_DESC },
        { label: leastRecent, value: SORT_BY_TYPE.LAST_MESSAGE_AT_ASC },
      ],
    },
    {
      title: t('CHAT_LIST.SORT_MENU.GROUPS.DATE_CREATED'),
      icon: 'i-lucide-calendar',
      options: [
        {
          label: t('CHAT_LIST.SORT_MENU.ORDERS.NEWEST_CONVERSATION'),
          value: SORT_BY_TYPE.CREATED_AT_DESC,
        },
        {
          label: t('CHAT_LIST.SORT_MENU.ORDERS.OLDEST_CONVERSATION'),
          value: SORT_BY_TYPE.CREATED_AT_ASC,
        },
      ],
    },
    {
      title: t('CHAT_LIST.SORT_MENU.GROUPS.PRIORITY'),
      icon: 'i-lucide-signal-high',
      options: [
        {
          label: t('CHAT_LIST.SORT_MENU.ORDERS.HIGHEST_PRIORITY'),
          value: SORT_BY_TYPE.PRIORITY_DESC,
        },
        {
          label: t('CHAT_LIST.SORT_MENU.ORDERS.LOWEST_PRIORITY'),
          value: SORT_BY_TYPE.PRIORITY_ASC,
        },
        {
          label: t('CHAT_LIST.SORT_MENU.ORDERS.PRIORITY_THEN_AGE'),
          value: SORT_BY_TYPE.PRIORITY_DESC_CREATED_AT_ASC,
        },
      ],
    },
    {
      title: t('CHAT_LIST.SORT_MENU.GROUPS.UNREAD_COUNT'),
      icon: 'i-lucide-message-square-dot',
      options: [
        {
          label: t('CHAT_LIST.SORT_MENU.ORDERS.HIGHEST_UNREAD'),
          value: SORT_BY_TYPE.UNREAD,
        },
      ],
    },
    {
      title: t('CHAT_LIST.SORT_MENU.GROUPS.PENDING_RESPONSE'),
      icon: 'i-lucide-hourglass',
      options: [
        {
          label: t('CHAT_LIST.SORT_MENU.ORDERS.LONGEST_WAITING'),
          value: SORT_BY_TYPE.WAITING_SINCE_ASC,
        },
        {
          label: t('CHAT_LIST.SORT_MENU.ORDERS.SHORTEST_WAITING'),
          value: SORT_BY_TYPE.WAITING_SINCE_DESC,
        },
      ],
    },
    {
      title: t('CHAT_LIST.SORT_MENU.GROUPS.LAST_SENDER'),
      icon: 'i-lucide-user-round',
      options: ['last_message_from_asc', 'last_message_from_desc'].map(
        value => ({
          value,
          label: t(`CHAT_LIST.SORT_ORDER_ITEMS.${value}.TEXT`),
        })
      ),
    },
    {
      title: t('CHAT_LIST.SORT_MENU.GROUPS.CUSTOM_ATTRIBUTES'),
      icon: 'i-lucide-list-filter',
      options: buildCustomConversationSortOptions(
        attributeDefinitions.value('conversation_attribute'),
        t
      ),
    },
  ]
    .map(section => ({
      ...section,
      options: section.options.filter(
        option =>
          sortOptions.value.includes(option.value) ||
          /^-?custom:/.test(option.value)
      ),
    }))
    .filter(section => section.options.length);
});

const activeChatStatusLabel = computed(
  () =>
    chatStatusOptions.value.find(m => m.value === selectedStatus.value)
      ?.label || ''
);

const saveSelectedFilter = (type, value) => {
  updateUISettings({
    conversations_filter_by: {
      status: type === 'status' ? value : currentStatusFilter.value,
      order_by: type === 'sort' ? value : currentSortBy.value,
    },
  });
};

const handleStatusChange = value => {
  emit('changeFilter', value, 'status');
  if (props.viewStatus) return;
  store.dispatch('setChatStatusFilter', value);
  saveSelectedFilter('status', value);
};

const handleSortChange = value => {
  emit('changeFilter', value, 'sort');
  store.dispatch('setChatSortFilter', value);
  saveSelectedFilter('sort', value);
};

useEmitter(CMD_SWITCH_STATUS, handleStatusChange);
</script>

<template>
  <DropdownContainer class="shrink-0">
    <template #trigger="{ isOpen, toggle }">
      <NextButton
        v-tooltip.right="t('CHAT_LIST.SORT_TOOLTIP_LABEL')"
        :aria-label="t('CHAT_LIST.SORT_TOOLTIP_LABEL')"
        :aria-expanded="isOpen"
        icon="i-lucide-arrow-up-down"
        intent="secondary"
        xs
        @click="toggle"
      />
    </template>
    <ul
      v-overlay-scrollbar
      :class="CHAT_ACTION_MENU_CLASS"
      class="grid gap-0 list-none m-0 max-h-[min(42rem,75dvh)] overflow-y-auto"
    >
      <li
        v-if="showStatusFilter"
        class="relative z-10 flex items-center justify-between gap-2 px-2.5"
      >
        <span
          class="flex items-center min-w-0 gap-1.5 text-xs font-medium leading-4 tracking-[0.2px] uppercase text-n-slate-10"
        >
          <Icon icon="i-lucide-circle-dot" class="size-3.5 shrink-0" />
          <span class="truncate">{{ t('CHAT_LIST.CHAT_SORT.STATUS') }}</span>
        </span>
        <SelectMenu
          :model-value="selectedStatus"
          :options="chatStatusOptions"
          :label="activeChatStatusLabel"
          sub-menu-position="bottom"
          class="[&>button]:!h-[1.625rem] [&>button]:!text-[0.8125rem]"
          @update:model-value="handleStatusChange"
        />
      </li>
      <template
        v-for="(section, index) in chatSortSections"
        :key="section.title"
      >
        <li v-if="index || showStatusFilter" role="presentation">
          <hr :class="CHAT_ACTION_MENU_SEPARATOR_CLASS" />
        </li>
        <li>
          <div
            class="flex items-center gap-1.5 px-2.5 py-1 text-xs font-medium leading-4 tracking-[0.2px] uppercase text-n-slate-10"
          >
            <Icon :icon="section.icon" class="size-3.5 shrink-0" />
            {{ section.title }}
          </div>
          <ul class="grid gap-0 list-none p-0 m-0">
            <DropdownItem
              v-for="option in section.options"
              :key="option.value"
              :click="() => handleSortChange(option.value)"
              :aria-label="`${section.title} · ${option.label}`"
              :aria-pressed="currentSortBy === option.value"
              class="justify-between !text-[0.8125rem]"
              :class="[
                CHAT_ACTION_MENU_ROW_CLASS,
                CHAT_ACTION_MENU_NEUTRAL_CLASS,
                { 'bg-n-alpha-2': currentSortBy === option.value },
              ]"
            >
              <span>{{ option.label }}</span>
              <span
                aria-hidden="true"
                class="i-lucide-check size-3.5 shrink-0 text-n-blue-11"
                :class="{ invisible: currentSortBy !== option.value }"
              />
            </DropdownItem>
          </ul>
        </li>
      </template>
    </ul>
  </DropdownContainer>
</template>
