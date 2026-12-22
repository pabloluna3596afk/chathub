<script setup>
import { computed, nextTick, ref } from 'vue';
import { onClickOutside, useEventListener } from '@vueuse/core';
import { useAccount } from 'dashboard/composables/useAccount';
import { useMapGetter } from 'dashboard/composables/store';
import { useDropdownPosition } from 'dashboard/composables/useDropdownPosition';
import { useI18n } from 'vue-i18n';
import Icon from 'next/icon/Icon.vue';
import Logo from 'next/icon/Logo.vue';
import TeleportWithDirection from 'next/TeleportWithDirection.vue';
import {
  CHAT_ACTION_MENU_CLASS,
  CHAT_ACTION_MENU_ROW_CLASS,
  CHAT_ACTION_MENU_NEUTRAL_CLASS,
  CHAT_ACTION_MENU_SEPARATOR_CLASS,
} from 'dashboard/helper/chatActionMenu';
import { CHAT_ACTION_TOOLTIP_CLASS } from 'dashboard/helper/chatActionTooltip';
import { SIDEBAR_FOCUS, CRM_RAISED_SURFACE } from './sidebarStyles';

const props = defineProps({ isCollapsed: { type: Boolean, default: false } });
const emit = defineEmits(['showCreateAccountModal']);
const { t } = useI18n();
const { accountId, currentAccount } = useAccount();
const currentUser = useMapGetter('getCurrentUser');
const globalConfig = useMapGetter('globalConfig/get');
const isOpen = ref(false);
const isPointerFocus = ref(false);
useEventListener(
  window,
  'keydown',
  () => {
    isPointerFocus.value = false;
  },
  { capture: true }
);
const trigger = ref(null);
const menu = ref(null);
const { fixedPosition } = useDropdownPosition(trigger, menu, isOpen, {
  align: 'start',
  side: 'inline-end',
  margin: 8,
});
const sortedCurrentUserAccounts = computed(() =>
  [...currentUser.value.accounts].sort((a, b) => a.name.localeCompare(b.name))
);
const showAccountSwitcher = computed(
  () =>
    sortedCurrentUserAccounts.value.length > 1 ||
    Boolean(globalConfig.value.createNewAccountFromDashboard)
);
const roleLabel = account =>
  account.custom_role_id
    ? account.custom_role.name
    : t(`AGENT_MGMT.AGENT_TYPES.${account.role.toUpperCase()}`);
const currentMembership = computed(() =>
  currentUser.value.accounts.find(account => account.id === accountId.value)
);
const close = () => {
  isOpen.value = false;
};
onClickOutside(menu, close, { ignore: [trigger] });
const focusItem = last => {
  const items = menu.value.querySelectorAll('[role="menuitem"]');
  items[last ? items.length - 1 : 0].focus();
};
const toggle = async (focusLast = false, focusMenu = true) => {
  if (!showAccountSwitcher.value) return;
  isOpen.value = !isOpen.value;
  if (isOpen.value && focusMenu) {
    await nextTick();
    focusItem(focusLast);
  }
};
const onKeydown = event => {
  if (!isOpen.value) return;
  if (event.key === 'Escape') {
    event.preventDefault();
    event.stopPropagation();
    close();
    trigger.value.focus();
  } else if (event.key === 'Tab') close();
  else if (['ArrowDown', 'ArrowUp', 'Home', 'End'].includes(event.key)) {
    event.preventDefault();
    const items = [...menu.value.querySelectorAll('[role="menuitem"]')];
    const index = items.indexOf(document.activeElement);
    if (event.key === 'Home' || event.key === 'End')
      focusItem(event.key === 'End');
    else
      items[
        (index + (event.key === 'ArrowDown' ? 1 : -1) + items.length) %
          items.length
      ].focus();
  }
};
const onChangeAccount = newId => {
  window.location.href = `/app/accounts/${newId}/dashboard`;
};
const emitNewAccount = () => {
  close();
  emit('showCreateAccountModal');
};
</script>

<template>
  <div class="min-w-0">
    <button
      id="sidebar-account-switcher"
      ref="trigger"
      v-tooltip="{
        content: props.isCollapsed ? currentAccount.name : '',
        popperClass: CHAT_ACTION_TOOLTIP_CLASS,
      }"
      type="button"
      :data-account-id="accountId"
      :aria-haspopup="showAccountSwitcher ? 'menu' : undefined"
      :aria-expanded="showAccountSwitcher ? isOpen : undefined"
      :aria-label="props.isCollapsed ? currentAccount.name : undefined"
      class="flex w-full min-w-0 items-center gap-2.5 rounded-lg px-3 py-1 text-start"
      :class="[
        isPointerFocus ? 'focus-visible:!outline-none' : SIDEBAR_FOCUS,
        props.isCollapsed ? 'justify-center' : '',
        showAccountSwitcher && 'hover:bg-black/5 dark:hover:bg-white/5',
        isOpen && 'bg-black/5 dark:bg-white/5',
      ]"
      @pointerdown="isPointerFocus = true"
      @click="toggle(false, $event.detail === 0)"
      @keydown.down.prevent.stop="isOpen ? focusItem(false) : toggle()"
      @keydown.up.prevent.stop="isOpen ? focusItem(true) : toggle(true)"
      @keydown.esc="onKeydown"
      @keydown.tab="close"
    >
      <span
        class="grid size-8 shrink-0 place-items-center rounded-[0.5625rem]"
        :class="CRM_RAISED_SURFACE"
      >
        <Logo class="size-5" />
      </span>
      <span
        v-if="!props.isCollapsed"
        class="flex min-w-0 flex-1 flex-col"
        aria-live="polite"
      >
        <span
          v-tooltip="{
            content: currentAccount.name,
            popperClass: CHAT_ACTION_TOOLTIP_CLASS,
          }"
          class="truncate text-sm font-semibold leading-5 text-crm-menu-strong dark:text-crm-menu-strong-dark"
        >
          {{ currentAccount.name }}
        </span>
        <span
          v-if="currentMembership"
          v-tooltip="{
            content: roleLabel(currentMembership),
            popperClass: CHAT_ACTION_TOOLTIP_CLASS,
          }"
          class="truncate text-xs leading-4 text-crm-menu-text dark:text-crm-menu-text-dark"
        >
          {{ roleLabel(currentMembership) }}
        </span>
      </span>
      <Icon
        v-if="showAccountSwitcher && !props.isCollapsed"
        icon="i-lucide-chevrons-up-down"
        class="size-3.5 shrink-0 text-crm-menu-muted dark:text-crm-menu-muted-dark"
      />
    </button>
    <TeleportWithDirection to="body">
      <div
        v-if="isOpen"
        ref="menu"
        data-dropdown-menu
        data-organization-menu
        role="menu"
        :aria-label="t('SIDEBAR_PRESENTATION.ORGANIZATIONS')"
        :class="[CHAT_ACTION_MENU_CLASS, fixedPosition.class]"
        class="!min-w-[13.75rem] !max-w-[min(24rem,calc(100vw-2rem))] overflow-y-auto"
        :style="fixedPosition.style"
        @keydown.stop="onKeydown"
      >
        <div
          class="px-2.5 pt-1 pb-1.5 text-xs text-crm-menu-muted dark:text-crm-menu-muted-dark"
        >
          {{ t('SIDEBAR_PRESENTATION.ORGANIZATIONS') }}
        </div>
        <button
          v-for="account in sortedCurrentUserAccounts"
          :id="`account-${account.id}`"
          :key="account.id"
          type="button"
          role="menuitem"
          :aria-current="account.id === accountId ? 'true' : undefined"
          :class="[
            CHAT_ACTION_MENU_ROW_CLASS,
            CHAT_ACTION_MENU_NEUTRAL_CLASS,
            SIDEBAR_FOCUS,
          ]"
          class="max-md:!min-h-11 [@media(hover:none)]:min-h-11"
          @click="onChangeAccount(account.id)"
        >
          <Icon
            icon="i-lucide-building-2"
            class="size-[0.9375rem] shrink-0 text-crm-menu-text dark:text-crm-menu-text-dark"
          />
          <span
            v-tooltip="{
              content: account.name,
              popperClass: CHAT_ACTION_TOOLTIP_CLASS,
            }"
            class="min-w-0 flex-1 truncate"
          >
            {{ account.name }}
          </span>
          <Icon
            v-if="account.id === accountId"
            icon="i-lucide-check"
            class="size-[0.9375rem] shrink-0 text-n-brand"
          />
          <span
            v-else
            v-tooltip="{
              content: roleLabel(account),
              popperClass: CHAT_ACTION_TOOLTIP_CLASS,
            }"
            class="max-w-32 truncate text-xs text-crm-menu-muted dark:text-crm-menu-muted-dark"
          >
            {{ roleLabel(account) }}
          </span>
        </button>
        <template v-if="globalConfig.createNewAccountFromDashboard">
          <hr :class="CHAT_ACTION_MENU_SEPARATOR_CLASS" />
          <button
            type="button"
            role="menuitem"
            :class="[
              CHAT_ACTION_MENU_ROW_CLASS,
              CHAT_ACTION_MENU_NEUTRAL_CLASS,
              SIDEBAR_FOCUS,
            ]"
            class="max-md:!min-h-11 [@media(hover:none)]:min-h-11"
            @click="emitNewAccount"
          >
            <Icon icon="i-lucide-plus" class="size-[0.9375rem] shrink-0" />{{
              t('SIDEBAR_PRESENTATION.CREATE_ORGANIZATION')
            }}
          </button>
        </template>
      </div>
    </TeleportWithDirection>
  </div>
</template>
