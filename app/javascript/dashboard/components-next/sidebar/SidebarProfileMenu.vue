<script setup>
import { vSidebarTooltip } from './sidebarTooltip';
import { SIDEBAR_FOCUS, SIDEBAR_COLLAPSED_CONTROL } from './sidebarStyles';
import { openCommandBar } from 'dashboard/helper/commandbar/openCommandBar';
import {
  computed,
  nextTick,
  onBeforeUnmount,
  onMounted,
  ref,
  watch,
} from 'vue';
import Auth from 'dashboard/api/auth';
import { useMapGetter } from 'dashboard/composables/store';
import { useI18n } from 'vue-i18n';
import Avatar from 'next/avatar/Avatar.vue';
import SidebarProfileMenuStatus from './SidebarProfileMenuStatus.vue';
import { FEATURE_FLAGS } from 'dashboard/featureFlags';

import {
  DropdownContainer,
  DropdownBody,
  DropdownSeparator,
  DropdownItem,
} from 'next/dropdown-menu/base';
import CustomBrandPolicyWrapper from '../../components/CustomBrandPolicyWrapper.vue';
import { emitter } from 'shared/helpers/mitt';
import YearInReviewModal from 'dashboard/components-next/year-in-review/YearInReviewModal.vue';
import {
  REVIEW_YEAR,
  useYearInReview,
} from 'dashboard/components-next/year-in-review/useYearInReview';

const props = defineProps({
  isCollapsed: { type: Boolean, default: false },
  isSidebarVisible: { type: Boolean, default: true },
});

const emit = defineEmits(['close', 'openKeyShortcutModal']);

defineOptions({
  inheritAttrs: false,
});

const { t } = useI18n();
const menu = ref(null);
const menuBody = ref(null);
const getProfileAvatar = () =>
  menu.value?.$el.querySelector('button [role=img]');
const getSidebar = () => menu.value?.$el.closest('aside');
watch(
  () => props.isSidebarVisible,
  visible => {
    if (!visible) menu.value?.close();
  }
);
watch(
  () => props.isCollapsed,
  () => menu.value?.close()
);
const focusMenuItem = async (last = false) => {
  await nextTick();
  const items = menuBody.value.$el.querySelectorAll('button, a[href]');
  (last ? items[items.length - 1] : items[0])?.focus();
};
const openFromKeyboard = (toggle, isOpen, last = false) => {
  if (!isOpen) toggle();
  focusMenuItem(last);
};
const navigateMenu = event => {
  if (!['ArrowDown', 'ArrowUp', 'Home', 'End'].includes(event.key)) return;
  event.preventDefault();
  event.stopPropagation();
  const items = Array.from(
    menuBody.value.$el.querySelectorAll('button, a[href]')
  );
  const index = items.indexOf(document.activeElement);
  let next =
    (index + (event.key === 'ArrowDown' ? 1 : -1) + items.length) %
    items.length;
  if (event.key === 'Home') next = 0;
  if (event.key === 'End') next = items.length - 1;
  items[next]?.focus();
};
const reviewModal = ref(null);
const { isAvailable: hasYearInReview } = useYearInReview();
const closeForActivity = () => menu.value?.close();
onMounted(() => emitter.on('backgroundTask:opened', closeForActivity));
onBeforeUnmount(() => emitter.off('backgroundTask:opened', closeForActivity));

const currentUser = useMapGetter('getCurrentUser');
const currentUserAvailability = useMapGetter('getCurrentUserAvailability');
const accountId = useMapGetter('getCurrentAccountId');
const globalConfig = useMapGetter('globalConfig/get');
const isFeatureEnabledonAccount = useMapGetter(
  'accounts/isFeatureEnabledonAccount'
);

const showChatSupport = computed(() => {
  return (
    isFeatureEnabledonAccount.value(
      accountId.value,
      FEATURE_FLAGS.CONTACT_CHATWOOT_SUPPORT_TEAM
    ) && globalConfig.value.chatwootInboxToken
  );
});

const toggleChatSupport = () => {
  if (window.$chatwoot) {
    window.$chatwoot.toggle();
  }
};

const menuItems = computed(() => {
  return [
    {
      show: hasYearInReview.value,
      showOnCustomBrandedInstance: true,
      label: t('YEAR_IN_REVIEW.SUMMARY.TITLE', { year: REVIEW_YEAR }),
      icon: 'i-lucide-chart-no-axes-combined',
      click: () => reviewModal.value?.open(),
    },
    {
      show: showChatSupport.value,
      showOnCustomBrandedInstance: false,
      label: t('SIDEBAR_ITEMS.CONTACT_SUPPORT'),
      icon: 'i-lucide-life-buoy',
      click: toggleChatSupport,
    },
    {
      show: true,
      showOnCustomBrandedInstance: true,
      label: t('SIDEBAR_ITEMS.KEYBOARD_SHORTCUTS'),
      icon: 'i-lucide-keyboard',
      click: () => {
        emit('openKeyShortcutModal');
      },
    },
    {
      show: true,
      showOnCustomBrandedInstance: true,
      label: t('SIDEBAR_ITEMS.PROFILE_SETTINGS'),
      icon: 'i-lucide-user-pen',
      link: { name: 'profile_settings_index' },
    },
    {
      show: true,
      showOnCustomBrandedInstance: true,
      label: t('SIDEBAR_ITEMS.APPEARANCE'),
      icon: 'i-lucide-palette',
      click: () => {
        openCommandBar({ page: 'appearance_settings' });
      },
    },
    {
      show: !!globalConfig.value.helpCenterURL,
      showOnCustomBrandedInstance: true,
      label: t('SIDEBAR_ITEMS.HELP_CENTER'),
      icon: 'i-lucide-life-buoy',
      link: globalConfig.value.helpCenterURL,
      nativeLink: true,
      target: '_blank',
    },
    {
      show: true,
      showOnCustomBrandedInstance: false,
      label: t('SIDEBAR_ITEMS.DOCS'),
      icon: 'i-lucide-book',
      link: 'https://www.chatwoot.com/hc/user-guide/en',
      nativeLink: true,
      target: '_blank',
    },
    {
      show: true,
      showOnCustomBrandedInstance: false,
      label: t('SIDEBAR_ITEMS.CHANGELOG'),
      icon: 'i-lucide-scroll-text',
      link: 'https://www.chatwoot.com/changelog/',
      nativeLink: true,
      target: '_blank',
    },
    {
      show: currentUser.value.type === 'SuperAdmin',
      showOnCustomBrandedInstance: true,
      label: t('SIDEBAR_ITEMS.SUPER_ADMIN_CONSOLE'),
      icon: 'i-lucide-castle',
      link: '/super_admin',
      nativeLink: true,
      target: '_blank',
    },
    {
      show: true,
      showOnCustomBrandedInstance: true,
      label: t('SIDEBAR_ITEMS.LOGOUT'),
      icon: 'i-lucide-power',
      click: Auth.logout,
      destructive: true,
    },
  ];
});

const allowedMenuItems = computed(() => {
  return menuItems.value.filter(item => item.show);
});
</script>

<template>
  <DropdownContainer
    ref="menu"
    class="relative min-w-0"
    :class="isCollapsed ? 'w-auto' : 'w-full'"
    :position-anchor="isCollapsed ? getProfileAvatar : null"
    :position-options="
      isCollapsed
        ? {
            side: 'inline-end',
            inlineAlign: 'end',
            align: 'start',
            container: getSidebar,
            margin: 0,
          }
        : undefined
    "
    @close="emit('close')"
  >
    <template #trigger="{ toggle, isOpen }">
      <button
        v-sidebar-tooltip="{
          content: currentUser.available_name,
          always: isCollapsed,
        }"
        type="button"
        class="flex gap-2 items-center p-1 text-left rounded-lg cursor-pointer hover:bg-n-alpha-1 max-md:min-h-11 max-md:min-w-11 [@media(hover:none)]:min-h-11 [@media(hover:none)]:min-w-11"
        :class="[
          { 'bg-n-alpha-1': isOpen },
          SIDEBAR_FOCUS,
          isCollapsed ? [SIDEBAR_COLLAPSED_CONTROL, '!p-0'] : 'w-full',
        ]"
        :aria-label="currentUser.available_name"
        :aria-expanded="isOpen"
        aria-haspopup="menu"
        @click="toggle"
        @keydown.down.prevent="openFromKeyboard(toggle, isOpen)"
        @keydown.up.prevent="openFromKeyboard(toggle, isOpen, true)"
      >
        <Avatar
          :size="isCollapsed ? 24 : 32"
          :name="currentUser.available_name"
          :src="currentUser.avatar_url"
          :status="currentUserAvailability"
          rounded-full
          class="flex-shrink-0"
        />
        <div v-if="!isCollapsed" class="min-w-0">
          <div class="text-sm font-medium leading-4 truncate text-n-slate-12">
            {{ currentUser.available_name }}
          </div>
          <div class="text-xs truncate text-n-slate-11">
            {{ currentUser.email }}
          </div>
        </div>
      </button>
    </template>
    <DropdownBody
      ref="menuBody"
      compact
      class="z-50"
      :class="isCollapsed ? '' : 'bottom-12 mb-2 ltr:left-0 rtl:right-0'"
      @keydown.capture="navigateMenu"
    >
      <SidebarProfileMenuStatus />
      <DropdownSeparator compact />
      <template v-for="item in allowedMenuItems" :key="item.label">
        <CustomBrandPolicyWrapper
          :show-on-custom-branded-instance="item.showOnCustomBrandedInstance"
        >
          <DropdownSeparator v-if="item.destructive" compact />
          <DropdownItem v-if="item.show" v-bind="item" compact />
        </CustomBrandPolicyWrapper>
      </template>
    </DropdownBody>
  </DropdownContainer>
  <YearInReviewModal ref="reviewModal" />
</template>
