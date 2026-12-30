<script setup>
import { vSidebarTooltip } from './sidebarTooltip';
import { computed, h } from 'vue';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import wootConstants from 'dashboard/constants/globals';
import { useAlert } from 'dashboard/composables';
import { useI18n } from 'vue-i18n';
import { useImpersonation } from 'dashboard/composables/useImpersonation';

import MenuPopover from 'next/dropdown-menu/MenuPopover.vue';
import { SIDEBAR_FOCUS } from './sidebarStyles';
import {
  CHAT_ACTION_MENU_ROW_CLASS,
  CHAT_ACTION_MENU_NEUTRAL_CLASS,
} from 'dashboard/helper/chatActionMenu';
import Icon from 'next/icon/Icon.vue';
import ToggleSwitch from 'dashboard/components-next/switch/Switch.vue';

const { t } = useI18n();
const store = useStore();
const currentUserAvailability = useMapGetter('getCurrentUserAvailability');
const currentAccountId = useMapGetter('getCurrentAccountId');
const currentUserAutoOffline = useMapGetter('getCurrentUserAutoOffline');

const { isImpersonating } = useImpersonation();

const { AVAILABILITY_STATUS_KEYS } = wootConstants;
const statusList = computed(() => {
  return [
    t('PROFILE_SETTINGS.FORM.AVAILABILITY.STATUS.ONLINE'),
    t('PROFILE_SETTINGS.FORM.AVAILABILITY.STATUS.BUSY'),
    t('PROFILE_SETTINGS.FORM.AVAILABILITY.STATUS.OFFLINE'),
  ];
});

const statusColors = ['bg-n-teal-9', 'bg-n-amber-9', 'bg-n-slate-9'];

const availabilityStatuses = computed(() => {
  return statusList.value.map((statusLabel, index) => ({
    label: statusLabel,
    value: AVAILABILITY_STATUS_KEYS[index],
    color: statusColors[index],
    icon: h('span', { class: [statusColors[index], 'size-2 rounded-full'] }),
    action: 'availability',
    isSelected:
      currentUserAvailability.value === AVAILABILITY_STATUS_KEYS[index],
    active: currentUserAvailability.value === AVAILABILITY_STATUS_KEYS[index],
  }));
});

const activeStatus = computed(() => {
  return availabilityStatuses.value.find(status => status.active);
});

const autoOfflineToggle = computed({
  get: () => currentUserAutoOffline.value,
  set: autoOffline => {
    store.dispatch('updateAutoOffline', {
      accountId: currentAccountId.value,
      autoOffline,
    });
  },
});

async function changeAvailabilityStatus(availability) {
  if (isImpersonating.value) {
    useAlert(t('PROFILE_SETTINGS.FORM.AVAILABILITY.IMPERSONATING_ERROR'));
    return;
  }
  const updated = await store.dispatch('updateAvailability', {
    availability,
    account_id: currentAccountId.value,
  });
  if (!updated) {
    useAlert(t('PROFILE_SETTINGS.FORM.AVAILABILITY.SET_AVAILABILITY_ERROR'));
  }
}
</script>

<template>
  <li>
    <MenuPopover
      chat-menu
      :menu-items="availabilityStatuses"
      :label="t('SIDEBAR.SET_YOUR_AVAILABILITY')"
      side="inline-end"
      align="start"
      panel-class="w-max"
      @action="item => changeAvailabilityStatus(item.value)"
    >
      <template #trigger="{ toggle, open }">
        <button
          type="button"
          role="menuitem"
          :class="[
            CHAT_ACTION_MENU_ROW_CLASS,
            CHAT_ACTION_MENU_NEUTRAL_CLASS,
            SIDEBAR_FOCUS,
          ]"
          class="[@media(hover:none)]:min-h-11"
          :aria-expanded="open"
          aria-haspopup="menu"
          @click="toggle"
        >
          <span class="size-4 shrink-0 grid place-items-center">
            <span class="size-2 rounded-full" :class="activeStatus.color" />
          </span>
          <span>{{ t('SIDEBAR.SET_YOUR_AVAILABILITY') }}</span>
          <span class="ms-auto text-n-slate-11">{{ activeStatus.label }}</span>
          <Icon
            icon="i-lucide-chevron-right"
            class="size-3.5 opacity-70 rtl:rotate-180"
          />
        </button>
      </template>
    </MenuPopover>
  </li>
  <li
    :class="CHAT_ACTION_MENU_ROW_CLASS"
    class="[@media(hover:none)]:min-h-11 cursor-default"
  >
    <span class="size-4 shrink-0" aria-hidden="true" />
    <div class="flex-grow min-w-0 flex items-center gap-1.5">
      <span class="leading-4">{{ $t('SIDEBAR.SET_AUTO_OFFLINE.TEXT') }}</span>
      <button
        v-sidebar-tooltip="{
          content: $t('SIDEBAR.SET_AUTO_OFFLINE.INFO_TEXT'),
          always: true,
        }"
        type="button"
        :aria-label="t('SIDEBAR.SET_AUTO_OFFLINE.INFO_TEXT')"
        :class="SIDEBAR_FOCUS"
        class="flex size-4 shrink-0 items-center justify-center rounded-sm p-0 leading-none text-n-slate-11"
      >
        <Icon icon="i-lucide-info" class="!block !size-4" />
      </button>
    </div>
    <ToggleSwitch
      v-model="autoOfflineToggle"
      :aria-label="t('SIDEBAR.SET_AUTO_OFFLINE.TEXT')"
    />
  </li>
</template>
