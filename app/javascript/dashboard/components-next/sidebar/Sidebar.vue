<script setup>
import {
  SIDEBAR_FOCUS,
  CRM_RAISED_SURFACE,
  CRM_COUNTER_SURFACE,
  CRM_CONTROL_HEIGHT,
  CRM_CONTROL_SQUARE,
  SIDEBAR_COLLAPSED_CONTROL,
  SIDEBAR_COLLAPSED_ICON,
} from './sidebarStyles';
import { useSidebarScrollbar } from './useSidebarScrollbar';
import { h, ref, computed, onMounted, watch, nextTick } from 'vue';
import { provideSidebarContext, useSidebarResize } from './provider';
import { useAccount } from 'dashboard/composables/useAccount';
import { useConfig } from 'dashboard/composables/useConfig';
import { usePolicy } from 'dashboard/composables/usePolicy';
import { useKbd } from 'dashboard/composables/utils/useKbd';
import { useMapGetter } from 'dashboard/composables/store';
import { useStore } from 'vuex';
import { useRoute, useRouter } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useSidebarKeyboardShortcuts } from './useSidebarKeyboardShortcuts';
import { buildCaptainMenu } from './captainMenu';
import { buildCitasMenu } from './citasMenu';
import { arrangeAiMenu } from './aiMenu';
import { groupSidebarChildren } from './sidebarSections';
import { useAlert } from 'dashboard/composables';
import ActivityButton from 'dashboard/components-next/BackgroundTasks/ActivityButton.vue';
import { useAdmin } from 'dashboard/composables/useAdmin';
import { vOnClickOutside } from '@vueuse/components';
import { FEATURE_FLAGS } from 'dashboard/featureFlags';
import { INSTALLATION_TYPES } from 'dashboard/constants/installationTypes';
import { useWindowSize, useEventListener, useTimeoutFn } from '@vueuse/core';

import Button from 'dashboard/components-next/button/Button.vue';
import SidebarGroup from './SidebarGroup.vue';
import SidebarProfileMenu from './SidebarProfileMenu.vue';
import { vSidebarTooltip } from './sidebarTooltip';
import SidebarChangelogCard from './SidebarChangelogCard.vue';
import SidebarChangelogButton from './SidebarChangelogButton.vue';
import ChannelLeaf from './ChannelLeaf.vue';
import LabelLeaf from './LabelLeaf.vue';
import TemplatesSidebarLeaf from './TemplatesSidebarLeaf.vue';
import ChannelIcon from 'next/icon/ChannelIcon.vue';
import TeamIcon from 'next/TeamIcon.vue';
import SidebarAccountSwitcher from './SidebarAccountSwitcher.vue';
import ComposeConversation from 'dashboard/components-next/NewConversation/ComposeConversation.vue';
import {
  SIDEBAR_SORT_SECTIONS,
  getSidebarSortOptions,
  resolveSidebarSort,
  sortSidebarItems,
} from 'dashboard/helper/sidebarSort';
import { isVoiceCallEnabled } from 'dashboard/helper/inbox';
import {
  resolveSidebarUpgradeFeature,
  shouldShowSidebarUpgradeText,
} from './sidebarUpgradeBadge';

const props = defineProps({
  isMobileSidebarOpen: {
    type: Boolean,
    default: false,
  },
});

const emit = defineEmits([
  'closeKeyShortcutModal',
  'openKeyShortcutModal',
  'showCreateAccountModal',
  'closeMobileSidebar',
]);

const { accountScopedRoute, isOnChatwootCloud, currentAccount } = useAccount();
const { isEnterprise } = useConfig();
const { checkInstallationType, shouldShow } = usePolicy();
const router = useRouter();
const canOpenRoute = name => {
  const meta = router.getRoutes().find(item => item.name === name)?.meta;
  return (
    !meta ||
    shouldShow(meta.featureFlag, meta.permissions, meta.installationTypes)
  );
};
const store = useStore();

const searchShortcut = useKbd([`$mod`, 'k']);
const { t } = useI18n();
const { isAdmin } = useAdmin();

const navigationRef = ref(null);
const navigationScrollbarClasses = useSidebarScrollbar(navigationRef);

const isACustomBrandedInstance = useMapGetter(
  'globalConfig/isACustomBrandedInstance'
);
const isRTL = useMapGetter('accounts/isRTL');

const { width: windowWidth } = useWindowSize();
const isMobile = computed(() => windowWidth.value < 768);

const accountId = useMapGetter('getCurrentAccountId');
const currentUserId = useMapGetter('getCurrentUserID');
const currentUser = useMapGetter('getCurrentUser');
const isFeatureEnabledonAccount = useMapGetter(
  'accounts/isFeatureEnabledonAccount'
);

const hasAdvancedAssignment = computed(() => {
  return isFeatureEnabledonAccount.value(
    accountId.value,
    FEATURE_FLAGS.ADVANCED_ASSIGNMENT
  );
});

const hasAgentAssignmentSettings = computed(
  () =>
    hasAdvancedAssignment.value ||
    (isAdmin.value && currentAccount.value?.contact_owner_available === true)
);

const hasConversationUnreadCounts = computed(() => {
  return isFeatureEnabledonAccount.value(
    accountId.value,
    FEATURE_FLAGS.CONVERSATION_UNREAD_COUNTS
  );
});

const hasFilteredUnreadCounts = computed(() => {
  return (
    hasConversationUnreadCounts.value &&
    isFeatureEnabledonAccount.value(
      accountId.value,
      FEATURE_FLAGS.UNREAD_COUNT_FOR_FILTERS
    )
  );
});

const hasCaptain = computed(() => {
  return isFeatureEnabledonAccount.value(
    accountId.value,
    FEATURE_FLAGS.CAPTAIN
  );
});

const route = useRoute();
const isUpgradeEligibleInstallation = computed(
  () =>
    currentUser.value?.type !== 'SuperAdmin' &&
    checkInstallationType([INSTALLATION_TYPES.CLOUD])
);
const resolveUpgradeFeature = to =>
  resolveSidebarUpgradeFeature(to?.name, {
    isFeatureEnabled: flag =>
      isFeatureEnabledonAccount.value(accountId.value, flag),
    isSupportedInstallation: isUpgradeEligibleInstallation.value,
  });
const conversationStats = useMapGetter('conversationStats/getStats');
// The stats only describe the list being shown, so the badge is only right on it.
const isOnCaptainList = computed(() =>
  ['conversation_ai', 'conversation_through_ai'].includes(route.name)
);
// Red: the ones waiting for a person. Otherwise grey: the ones Captain attends
// now. Otherwise nothing.
const captainWaitingCount = computed(() =>
  isOnCaptainList.value ? conversationStats.value.captainWaitingCount || 0 : 0
);
const captainAttendedCount = computed(() =>
  isOnCaptainList.value ? conversationStats.value.aiCount || 0 : 0
);
const captainMenuBadge = computed(() => {
  if (captainWaitingCount.value) {
    return {
      count: captainWaitingCount.value,
      tone: 'danger',
      tooltip: t('SIDEBAR.AI_CONVERSATIONS_TOOLTIP_WAITING', {
        count: captainWaitingCount.value,
      }),
    };
  }
  if (captainAttendedCount.value) {
    return {
      count: captainAttendedCount.value,
      tone: 'default',
      tooltip: t('SIDEBAR.AI_CONVERSATIONS_TOOLTIP', {
        count: captainAttendedCount.value,
      }),
    };
  }
  return { count: 0, tone: 'default', tooltip: '' };
});

const hasDataImport = computed(() => {
  return isFeatureEnabledonAccount.value(
    accountId.value,
    FEATURE_FLAGS.DATA_IMPORT
  );
});

const hasInternalTasks = computed(() => {
  return isFeatureEnabledonAccount.value(
    accountId.value,
    FEATURE_FLAGS.INTERNAL_TASKS
  );
});

const hasCalendars = computed(() => {
  return isFeatureEnabledonAccount.value(
    accountId.value,
    FEATURE_FLAGS.CALENDAR
  );
});

const hasGoogleConnection = useMapGetter(
  'calendarConnections/hasGoogleConnection'
);
watch(
  [accountId, hasCalendars, isAdmin],
  async ([id, enabled, admin]) => {
    if (!id || !enabled || !admin) return;
    try {
      await store.dispatch('calendarConnections/get', id);
    } catch {
      useAlert(t('INTEGRATION_SETTINGS.CALENDARS.LOAD_ERROR'));
    }
  },
  { immediate: true }
);

const hasFlows = computed(() => {
  return isFeatureEnabledonAccount.value(
    accountId.value,
    FEATURE_FLAGS.FLOWS_V1
  );
});

const globalConfig = useMapGetter('globalConfig/get');
// Account feature is source of truth; globalConfig is temporary kill-switch AND.
const hasInternalChats = computed(() => {
  const accountEnabled = isFeatureEnabledonAccount.value(
    accountId.value,
    FEATURE_FLAGS.INTERNAL_CHATS
  );
  return accountEnabled && Boolean(globalConfig.value?.internalChatsEnabled);
});

const fetchConversationUnreadCounts = ([currentAccountId, isEnabled]) => {
  if (!currentAccountId) return;

  if (!isEnabled) {
    store.dispatch('conversationUnreadCounts/clear');
    return;
  }

  store.dispatch('conversationUnreadCounts/get');
};

const fetchSidebarSortPreferences = ([currentAccountId, userId]) => {
  if (!currentAccountId || !userId) return;
  store.dispatch('sidebarSortPreferences/initialize');
};

const toggleShortcutModalFn = show => {
  if (show) {
    emit('openKeyShortcutModal');
  } else {
    emit('closeKeyShortcutModal');
  }
};

useSidebarKeyboardShortcuts(toggleShortcutModalFn);

const expandedItem = ref(null);

const setExpandedItem = name => {
  expandedItem.value = expandedItem.value === name ? null : name;
};

const {
  sidebarWidth,
  isCollapsed,
  setSidebarWidth,
  saveWidth,
  snapToCollapsed,
  snapToExpanded,
  COLLAPSED_THRESHOLD,
} = useSidebarResize();
const showUpgradeText = computed(() => {
  return shouldShowSidebarUpgradeText(
    isMobile.value ? 200 : sidebarWidth.value
  );
});

// On mobile, sidebar is always expanded (flyout mode)
const isEffectivelyCollapsed = computed(
  () => !isMobile.value && isCollapsed.value
);

// Resize handle logic
const isResizing = ref(false);
const startX = ref(0);
const startWidth = ref(0);

provideSidebarContext({
  resolveUpgradeFeature,
  showUpgradeText,
  expandedItem,
  setExpandedItem,
  isCollapsed: isEffectivelyCollapsed,
  isMobile,
  sidebarWidth,
  isResizing,
});

// Get clientX from mouse or touch event
const getClientX = event =>
  event.touches ? event.touches[0].clientX : event.clientX;

const onResizeStart = event => {
  isResizing.value = true;
  startX.value = getClientX(event);
  startWidth.value = sidebarWidth.value;
  Object.assign(document.body.style, {
    cursor: 'col-resize',
    userSelect: 'none',
  });
  // Prevent default to avoid scrolling on touch
  event.preventDefault();
};

const onResizeMove = event => {
  if (!isResizing.value) return;

  const delta = isRTL.value
    ? startX.value - getClientX(event)
    : getClientX(event) - startX.value;
  setSidebarWidth(startWidth.value + delta);
};

const onResizeEnd = () => {
  if (!isResizing.value) return;

  isResizing.value = false;
  Object.assign(document.body.style, { cursor: '', userSelect: '' });

  // Snap to collapsed state if below threshold
  if (sidebarWidth.value < COLLAPSED_THRESHOLD) {
    snapToCollapsed();
  } else {
    saveWidth();
  }
};

const onResizeHandleDoubleClick = () => {
  if (isCollapsed.value) snapToExpanded();
  else snapToCollapsed();
};

// Support both mouse and touch events
useEventListener(document, 'mousemove', onResizeMove);
useEventListener(document, 'mouseup', onResizeEnd);
useEventListener(document, 'touchmove', onResizeMove, { passive: false });
useEventListener(document, 'touchend', onResizeEnd);

const inboxes = useMapGetter('inboxes/getInboxes');
const hasVoiceInboxes = computed(() =>
  (inboxes.value || []).some(isVoiceCallEnabled)
);
const hasVoiceFeature = computed(() =>
  isFeatureEnabledonAccount.value(accountId.value, FEATURE_FLAGS.CHANNEL_VOICE)
);
const isCallsAvailable = computed(
  () =>
    (isOnChatwootCloud.value || isEnterprise) &&
    hasVoiceFeature.value &&
    hasVoiceInboxes.value
);
const labels = useMapGetter('labels/getLabelsOnSidebar');
const allUnreadCount = useMapGetter(
  'conversationUnreadCounts/getAllUnreadCount'
);
const getInboxUnreadCount = useMapGetter(
  'conversationUnreadCounts/getInboxUnreadCount'
);
const getLabelUnreadCount = useMapGetter(
  'conversationUnreadCounts/getLabelUnreadCount'
);
const getTeamUnreadCount = useMapGetter(
  'conversationUnreadCounts/getTeamUnreadCount'
);
const mentionsUnreadCount = useMapGetter(
  'conversationUnreadCounts/getMentionsUnreadCount'
);
const participatingUnreadCount = useMapGetter(
  'conversationUnreadCounts/getParticipatingUnreadCount'
);
const unattendedUnreadCount = useMapGetter(
  'conversationUnreadCounts/getUnattendedUnreadCount'
);
const getFolderUnreadCount = useMapGetter(
  'conversationUnreadCounts/getFolderUnreadCount'
);
const teams = useMapGetter('teams/getMyTeams');
const contactCustomViews = useMapGetter('customViews/getContactCustomViews');
const conversationCustomViews = useMapGetter(
  'customViews/getConversationCustomViews'
);
const getSidebarSectionSort = useMapGetter(
  'sidebarSortPreferences/getSectionSort'
);

const myTaskAttention = useMapGetter('internalTasks/getMyTaskAttention');
const myOpenTaskCount = useMapGetter('internalTasks/getMyOpenTaskCount');
const myTaskCountLabel = computed(() =>
  [
    t('INTERNAL_TASKS.SIDEBAR_COUNT.TASKS', myOpenTaskCount.value),
    t('INTERNAL_TASKS.SIDEBAR_COUNT.OVERDUE', myTaskAttention.value.overdue),
    t('INTERNAL_TASKS.SIDEBAR_COUNT.URGENT', myTaskAttention.value.urgent),
  ].join(' \u00b7 ')
);
const nextTaskDue = computed(() =>
  Date.parse(myTaskAttention.value.next_due_at)
);
const MAX_TIMEOUT = 2147483647;
const { start: scheduleTaskExpiry, stop: stopTaskExpiry } = useTimeoutFn(
  () => {
    if (nextTaskDue.value > Date.now()) scheduleTaskExpiry();
    else store.dispatch('internalTasks/fetchTabCounts');
  },
  computed(() =>
    Math.min(
      MAX_TIMEOUT,
      Math.max(0, (nextTaskDue.value || Date.now()) - Date.now() + 100)
    )
  ),
  { immediate: false }
);
watch(
  [hasInternalTasks, nextTaskDue],
  ([enabled, nextDue]) => {
    stopTaskExpiry();
    if (enabled && Number.isFinite(nextDue)) scheduleTaskExpiry();
  },
  { immediate: true }
);
useEventListener(document, 'visibilitychange', () => {
  if (
    document.visibilityState === 'visible' &&
    hasInternalTasks.value &&
    nextTaskDue.value <= Date.now()
  ) {
    stopTaskExpiry();
    store.dispatch('internalTasks/fetchTabCounts');
  }
});

const taskListHandlesSummary = computed(
  () =>
    route.name === 'tasks_dashboard_index' ||
    (route.name === 'tasks_dashboard_show' && !isMobile.value)
);
onMounted(() => {
  store.dispatch('labels/get');
  store.dispatch('inboxes/get');
  store.dispatch('notifications/unReadCount');
  store.dispatch('teams/get');
  store.dispatch('attributes/get');
  store.dispatch('customViews/get', 'conversation');
  store.dispatch('customViews/get', 'contact');
  if (hasInternalTasks.value && !taskListHandlesSummary.value) {
    store.dispatch('internalTasks/fetchTabCounts');
  }
});

watch(hasInternalTasks, enabled => {
  if (enabled && !taskListHandlesSummary.value)
    store.dispatch('internalTasks/fetchTabCounts');
});

watch([accountId, hasConversationUnreadCounts], fetchConversationUnreadCounts, {
  immediate: true,
});

watch([accountId, currentUserId], fetchSidebarSortPreferences, {
  immediate: true,
});

const hasUnreadCountsForSection = section => {
  if (section === SIDEBAR_SORT_SECTIONS.FOLDERS) {
    return hasFilteredUnreadCounts.value;
  }

  return hasConversationUnreadCounts.value;
};

const getSortOptionsForSection = section =>
  getSidebarSortOptions(section, {
    hasUnreadCounts: hasUnreadCountsForSection(section),
  });

const getSortForSection = section =>
  resolveSidebarSort(section, getSidebarSectionSort.value(section), {
    hasUnreadCounts: hasUnreadCountsForSection(section),
  });

const updateSortPreference = (section, sortBy) => {
  store.dispatch('sidebarSortPreferences/setSectionSort', {
    section,
    sortBy,
  });
};

const buildSortConfig = section => ({
  sortOptions: getSortOptionsForSection(section),
  activeSort: getSortForSection(section),
  onSortChange: sortBy => updateSortPreference(section, sortBy),
});

const sortedFolders = computed(() =>
  sortSidebarItems(conversationCustomViews.value, {
    sortBy: getSortForSection(SIDEBAR_SORT_SECTIONS.FOLDERS),
    labelKey: view => view.name,
    unreadCountKey: view => getFolderUnreadCount.value(view.id),
  })
);

const sortedTeams = computed(() =>
  sortSidebarItems(teams.value, {
    sortBy: getSortForSection(SIDEBAR_SORT_SECTIONS.TEAMS),
    labelKey: team => team.name,
    unreadCountKey: team => getTeamUnreadCount.value(team.id),
  })
);

const sortedInboxes = computed(() =>
  sortSidebarItems(inboxes.value, {
    sortBy: getSortForSection(SIDEBAR_SORT_SECTIONS.CHANNELS),
    labelKey: inbox => inbox.name,
    unreadCountKey: inbox => getInboxUnreadCount.value(inbox.id),
  })
);

const sortedLabels = computed(() =>
  sortSidebarItems(labels.value, {
    sortBy: getSortForSection(SIDEBAR_SORT_SECTIONS.LABELS),
    labelKey: label => label.title,
    unreadCountKey: label => getLabelUnreadCount.value(label.id),
  })
);

const closeMobileSidebar = () => {
  if (!props.isMobileSidebarOpen) return;
  emit('closeMobileSidebar');
};

// Choosing the page already on screen changes no route, so close the drawer here.
const closeMobileSidebarOnLink = event => {
  if (isMobile.value && event.target.closest('a')) closeMobileSidebar();
};

const closeMobileSidebarFromHeader = async () => {
  closeMobileSidebar();
  await nextTick();
  document.querySelector('#mobile-sidebar-launcher button').focus();
};

const newReportRoutes = () => [
  {
    name: 'Reports Agent',
    label: t('SIDEBAR.REPORTS_AGENT'),
    to: accountScopedRoute('agent_reports_index'),
    activeOn: ['agent_reports_show'],
  },
  {
    name: 'Reports Label',
    label: t('SIDEBAR.REPORTS_LABEL'),
    to: accountScopedRoute('label_reports_index'),
  },
  {
    name: 'Reports Inbox',
    label: t('SIDEBAR.REPORTS_INBOX'),
    to: accountScopedRoute('inbox_reports_index'),
    activeOn: ['inbox_reports_show'],
  },
  {
    name: 'Reports Team',
    label: t('SIDEBAR.REPORTS_TEAM'),
    to: accountScopedRoute('team_reports_index'),
    activeOn: ['team_reports_show'],
  },
];

const reportRoutes = computed(() => newReportRoutes());
const sectionLabels = computed(() => ({
  Inbox: t('SIDEBAR_PRESENTATION.WORK'),
  Contacts: t('SIDEBAR_PRESENTATION.CUSTOMERS'),
  Reports: t('SIDEBAR_PRESENTATION.MANAGEMENT'),
}));

const menuItems = computed(() => {
  const items = [
    {
      name: 'Inbox',
      label: t('SIDEBAR.INBOX'),
      icon: 'i-lucide-inbox',
      to: accountScopedRoute('inbox_view'),
      activeOn: ['inbox_view', 'inbox_view_conversation'],
      getterKeys: {
        count: 'notifications/getUnreadCount',
      },
    },
  ];

  if (hasInternalTasks.value) {
    items.push({
      name: 'Tasks',
      countLabel: myTaskCountLabel.value,
      label: t('SIDEBAR.TASKS'),
      icon: 'i-lucide-list-checks',
      to: accountScopedRoute('tasks_dashboard_index'),
      activeOn: ['tasks_dashboard_index', 'tasks_dashboard_show'],
      showBeta: true,
      getterKeys: {
        count: 'internalTasks/getMyOpenTaskCount',
        countTone: 'internalTasks/getMyTaskCountTone',
      },
    });
  }

  if (hasCalendars.value) {
    items.push({
      name: 'Calendars',
      label: t('SIDEBAR.CALENDARS'),
      icon: 'i-lucide-calendar',
      to: accountScopedRoute('calendars_dashboard_index'),
      activeOn: ['calendars_dashboard_index'],
    });
  }

  if (
    isFeatureEnabledonAccount.value(
      accountId.value,
      FEATURE_FLAGS.SALES_PIPELINE
    )
  ) {
    items.push({
      name: 'Sales',
      label: t('SALES_PIPELINE.TITLE'),
      icon: 'i-lucide-square-kanban',
      to: accountScopedRoute('sales_dashboard_index'),
      activeOn: ['sales_dashboard_index', 'sales_dashboard_board'],
      showBeta: true,
    });
  }

  if (hasInternalChats.value) {
    items.push({
      name: 'Team chats',
      label: t('SIDEBAR.INTERNAL_CHATS'),
      icon: 'i-lucide-messages-square',
      to: accountScopedRoute('internal_chats_index'),
      activeOn: ['internal_chats_index', 'internal_chats_show'],
    });
  }

  items.push(
    {
      name: 'Conversation',
      label: t('SIDEBAR.CONVERSATIONS'),
      icon: 'i-lucide-message-circle',
      children: [
        {
          name: 'All',
          label: t('SIDEBAR_PRESENTATION.ALL_CONVERSATIONS'),
          icon: 'i-lucide-inbox',
          badgeCount: allUnreadCount.value,
          activeOn: ['inbox_conversation'],
          to: accountScopedRoute('home'),
        },
        {
          name: 'Mentions',
          label: t('SIDEBAR.MENTIONED_CONVERSATIONS'),
          icon: 'i-lucide-at-sign',
          badgeCount: hasFilteredUnreadCounts.value
            ? mentionsUnreadCount.value
            : 0,
          badgeTone: 'attention',
          activeOn: ['conversation_through_mentions'],
          to: accountScopedRoute('conversation_mentions'),
        },
        {
          name: 'Participating',
          label: t('SIDEBAR.PARTICIPATING_CONVERSATIONS'),
          icon: 'i-lucide-user-round-check',
          badgeCount: hasFilteredUnreadCounts.value
            ? participatingUnreadCount.value
            : 0,
          activeOn: ['conversation_through_participating'],
          to: accountScopedRoute('conversation_participating'),
        },
        {
          name: 'Unattended',
          activeOn: ['conversation_through_unattended'],
          label: t('SIDEBAR.UNATTENDED_CONVERSATIONS'),
          icon: 'i-lucide-clock-alert',
          badgeCount: hasFilteredUnreadCounts.value
            ? unattendedUnreadCount.value
            : 0,
          badgeTone: 'urgent',
          to: accountScopedRoute('conversation_unattended'),
        },
        ...(hasCaptain.value
          ? [
              {
                name: 'AiConversations',
                label: t('SIDEBAR.AI_CONVERSATIONS'),
                icon: 'i-woot-captain',
                badgeCount: captainMenuBadge.value.count,
                badgeTone: captainMenuBadge.value.tone,
                tooltip: captainMenuBadge.value.tooltip,
                activeOn: ['conversation_through_ai'],
                to: accountScopedRoute('conversation_ai'),
              },
            ]
          : []),
        {
          name: 'Folders',
          label: t('SIDEBAR.CUSTOM_VIEWS_FOLDER'),
          icon: 'i-lucide-folder',
          activeOn: ['conversations_through_folders'],
          ...buildSortConfig(SIDEBAR_SORT_SECTIONS.FOLDERS),
          collapsible: true,
          children: sortedFolders.value.map(view => ({
            name: `${view.name}-${view.id}`,
            label: view.name,
            badgeCount: hasFilteredUnreadCounts.value
              ? getFolderUnreadCount.value(view.id)
              : 0,
            to: accountScopedRoute('folder_conversations', { id: view.id }),
          })),
        },
        {
          name: 'Teams',
          label: t('SIDEBAR.TEAMS'),
          icon: 'i-lucide-users',
          activeOn: ['conversations_through_team'],
          ...buildSortConfig(SIDEBAR_SORT_SECTIONS.TEAMS),
          collapsible: true,
          children: sortedTeams.value.map(team => ({
            name: `${team.name}-${team.id}`,
            label: team.name,
            badgeCount: getTeamUnreadCount.value(team.id),
            icon: h(TeamIcon, { team, class: '!size-3.5' }),
            to: accountScopedRoute('team_conversations', { teamId: team.id }),
          })),
        },
        {
          name: 'Channels',
          label: t('SIDEBAR.CHANNELS'),
          icon: 'i-lucide-mailbox',
          activeOn: ['conversation_through_inbox'],
          ...buildSortConfig(SIDEBAR_SORT_SECTIONS.CHANNELS),
          collapsible: true,
          children: sortedInboxes.value.map(inbox => ({
            name: `${inbox.name}-${inbox.id}`,
            label: inbox.name,
            badgeCount: getInboxUnreadCount.value(inbox.id),
            icon: h(ChannelIcon, {
              inbox,
              variant: 'colored-line',
              class: 'size-[0.9375rem]',
            }),
            to: accountScopedRoute('inbox_dashboard', { inbox_id: inbox.id }),
            component: leafProps =>
              h(ChannelLeaf, {
                label: leafProps.label,
                active: leafProps.active,
                inbox,
                badgeCount: leafProps.badgeCount,
              }),
          })),
        },
        {
          name: 'Labels',
          label: t('SIDEBAR.LABELS'),
          icon: 'i-lucide-tag',
          activeOn: ['conversations_through_label'],
          ...buildSortConfig(SIDEBAR_SORT_SECTIONS.LABELS),
          collapsible: true,
          children: sortedLabels.value.map(label => ({
            name: `${label.title}-${label.id}`,
            label: label.title,
            badgeCount: getLabelUnreadCount.value(label.id),
            to: accountScopedRoute('label_conversations', {
              label: label.title,
            }),
            component: leafProps =>
              h(LabelLeaf, {
                label: leafProps.label,
                active: leafProps.active,
                badgeCount: leafProps.badgeCount,
              }),
          })),
        },
      ],
    },
    {
      name: 'Captain',
      icon: 'i-woot-captain',
      label: t('SIDEBAR.CAPTAIN'),
      activeOn: ['captain_assistants_create_index'],
      children: buildCaptainMenu({
        isAdmin: isAdmin.value,
        t,
        accountScopedRoute,
      }),
    },
    ...(isCallsAvailable.value
      ? [
          {
            name: 'Calls',
            label: t('SIDEBAR.CALLS'),
            icon: 'i-lucide-phone',
            to: accountScopedRoute('calls_dashboard_index'),
            activeOn: ['calls_dashboard_index'],
          },
        ]
      : []),
    {
      name: 'Contacts',
      label: t('SIDEBAR.CONTACTS'),
      icon: 'i-lucide-contact',
      children: [
        {
          name: 'All Contacts',
          label: t('SIDEBAR.ALL_CONTACTS'),
          to: accountScopedRoute(
            'contacts_dashboard_index',
            {},
            { page: 1, search: undefined }
          ),
          activeOn: ['contacts_dashboard_index', 'contacts_edit'],
        },
        {
          name: 'Active',
          label: t('SIDEBAR.ACTIVE'),
          to: accountScopedRoute('contacts_dashboard_active'),
          activeOn: ['contacts_dashboard_active'],
        },
        {
          name: 'Segments',
          icon: 'i-lucide-group',
          label: t('SIDEBAR.CUSTOM_VIEWS_SEGMENTS'),
          collapsible: true,
          children: contactCustomViews.value.map(view => ({
            name: `${view.name}-${view.id}`,
            label: view.name,
            to: accountScopedRoute(
              'contacts_dashboard_segments_index',
              { segmentId: view.id },
              { page: 1 }
            ),
            activeOn: [
              'contacts_dashboard_segments_index',
              'contacts_edit_segment',
            ],
          })),
        },
        {
          name: 'Tagged With',
          icon: 'i-lucide-tag',
          label: t('SIDEBAR.TAGGED_WITH'),
          collapsible: true,
          children: labels.value.map(label => ({
            name: `${label.title}-${label.id}`,
            label: label.title,
            to: accountScopedRoute(
              'contacts_dashboard_labels_index',
              { label: label.title },
              { page: 1, search: undefined }
            ),
            activeOn: [
              'contacts_dashboard_labels_index',
              'contacts_edit_label',
            ],
            component: leafProps =>
              h(LabelLeaf, {
                label: leafProps.label,
                active: leafProps.active,
                badgeCount: leafProps.badgeCount,
              }),
          })),
        },
      ],
    },
    {
      name: 'Companies',
      label: t('SIDEBAR.COMPANIES'),
      icon: 'i-lucide-building-2',
      children: [
        {
          name: 'All Companies',
          label: t('SIDEBAR.ALL_COMPANIES'),
          to: accountScopedRoute(
            'companies_dashboard_index',
            {},
            { page: 1, search: undefined }
          ),
          activeOn: ['companies_dashboard_index', 'companies_dashboard_show'],
        },
      ],
    },
    {
      name: 'Campaigns',
      label: t('SIDEBAR.CAMPAIGNS'),
      icon: 'i-lucide-megaphone',
      children: [
        {
          name: 'WhatsApp',
          label: t('SIDEBAR.WHATSAPP'),
          to: accountScopedRoute('campaigns_whatsapp_index'),
        },
        {
          name: 'SMS',
          label: t('SIDEBAR.SMS'),
          to: accountScopedRoute('campaigns_sms_index'),
        },
        {
          name: 'Live chat',
          label: t('SIDEBAR.LIVE_CHAT'),
          to: accountScopedRoute('campaigns_livechat_index'),
        },
      ],
    },
    {
      name: 'Portals',
      label: t('SIDEBAR.HELP_CENTER.TITLE'),
      icon: 'i-lucide-library-big',
      children: [
        {
          name: 'Articles',
          label: t('SIDEBAR.HELP_CENTER.ARTICLES'),
          activeOn: [
            'portals_articles_index',
            'portals_articles_new',
            'portals_articles_edit',
          ],
          to: accountScopedRoute('portals_index', {
            navigationPath: 'portals_articles_index',
          }),
        },
        {
          name: 'Categories',
          label: t('SIDEBAR.HELP_CENTER.CATEGORIES'),
          activeOn: [
            'portals_categories_index',
            'portals_categories_articles_index',
            'portals_categories_articles_edit',
          ],
          to: accountScopedRoute('portals_index', {
            navigationPath: 'portals_categories_index',
          }),
        },
        {
          name: 'Locales',
          label: t('SIDEBAR.HELP_CENTER.LOCALES'),
          activeOn: ['portals_locales_index'],
          to: accountScopedRoute('portals_index', {
            navigationPath: 'portals_locales_index',
          }),
        },
        {
          name: 'Settings',
          label: t('SIDEBAR.HELP_CENTER.SETTINGS'),
          activeOn: ['portals_settings_index'],
          to: accountScopedRoute('portals_index', {
            navigationPath: 'portals_settings_index',
          }),
        },
      ],
    },
    {
      name: 'Reports',
      label: t('SIDEBAR.REPORTS'),
      icon: 'i-lucide-chart-spline',
      children: [
        {
          name: 'Report Overview',
          label: t('SIDEBAR.REPORTS_OVERVIEW'),
          to: accountScopedRoute('account_overview_reports'),
        },
        {
          name: 'Report Conversation',
          label: t('SIDEBAR.REPORTS_CONVERSATION'),
          to: accountScopedRoute('conversation_reports'),
        },
        ...reportRoutes.value,
        {
          name: 'Reports CSAT',
          label: t('SIDEBAR.CSAT'),
          to: accountScopedRoute('csat_reports'),
        },
        {
          name: 'Reports SLA',
          label: t('SIDEBAR.REPORTS_SLA'),
          to: accountScopedRoute('sla_reports'),
        },
        {
          name: 'Reports Bot',
          label: t('SIDEBAR.REPORTS_BOT'),
          to: accountScopedRoute('bot_reports'),
        },
        {
          name: 'Report Panels',
          label: t('SIDEBAR.REPORTS_PANELS'),
          to: accountScopedRoute('report_panels_index'),
          activeOn: [
            'report_panels_index',
            'report_panels_show',
            'report_panels_new',
            'report_panels_edit',
          ],
        },
      ],
    },
    {
      name: 'Settings',
      label: t('SIDEBAR.SETTINGS'),
      icon: 'i-lucide-bolt',
      children: [
        {
          name: 'Settings Account Settings',
          label: t('SIDEBAR_PRESENTATION.ACCOUNT_SETTINGS'),
          icon: 'i-lucide-briefcase',
          to: accountScopedRoute('general_settings_index'),
        },
        ...(hasCaptain.value
          ? [
              {
                name: 'Settings AI',
                label: t('SIDEBAR.AI'),
                icon: 'i-lucide-sparkles',
                to: accountScopedRoute('ai_settings_index'),
              },
            ]
          : []),
        // {
        //   name: 'Settings Captain',
        //   label: t('SIDEBAR.CAPTAIN_AI'),
        //   icon: 'i-woot-captain',
        //   to: accountScopedRoute('captain_settings_index'),
        // },
        {
          name: 'Settings Agents',
          label: t('SIDEBAR.AGENTS'),
          icon: 'i-lucide-square-user',
          to: accountScopedRoute('agent_list'),
        },
        {
          name: 'Settings Teams',
          label: t('SIDEBAR.TEAMS'),
          icon: 'i-lucide-users',
          activeOn: [
            'settings_teams_list',
            'settings_teams_new',
            'settings_teams_finish',
            'settings_teams_add_agents',
            'settings_teams_show',
            'settings_teams_edit',
            'settings_teams_edit_members',
            'settings_teams_edit_finish',
          ],
          to: accountScopedRoute('settings_teams_list'),
        },
        ...(hasAgentAssignmentSettings.value
          ? [
              {
                name: 'Settings Agent Assignment',
                label: t('SIDEBAR.AGENT_ASSIGNMENT'),
                icon: 'i-lucide-user-cog',
                activeOn: [
                  'assignment_policy_index',
                  'contact_owner_settings',
                  'agent_assignment_policy_index',
                  'agent_assignment_policy_create',
                  'agent_assignment_policy_edit',
                  'agent_capacity_policy_index',
                  'agent_capacity_policy_create',
                  'agent_capacity_policy_edit',
                ],
                to: accountScopedRoute('assignment_policy_index'),
              },
            ]
          : []),
        {
          name: 'Settings Inboxes',
          label: t('SIDEBAR.INBOXES'),
          icon: 'i-lucide-inbox',
          activeOn: [
            'settings_inbox_list',
            'settings_inbox_show',
            'settings_inbox_new',
            'settings_inbox_finish',
            'settings_inboxes_page_channel',
            'settings_inboxes_add_agents',
          ],
          to: accountScopedRoute('settings_inbox_list'),
        },
        {
          name: 'Settings Templates',
          label: t('SIDEBAR.WHATSAPP_TEMPLATES'),
          icon: 'i-lucide-layout-template',
          to: accountScopedRoute('settings_templates'),
          showTemplateSync: true,
          component: leafProps =>
            h(TemplatesSidebarLeaf, {
              label: leafProps.label,
              active: leafProps.active,
              icon: 'i-lucide-layout-template',
            }),
        },
        ...buildCitasMenu({
          isAdmin: isAdmin.value,
          hasCalendars: hasCalendars.value,
          hasGoogleConnection: hasGoogleConnection.value(accountId.value),
          t,
          accountScopedRoute,
        }),
        {
          name: 'Settings Labels',
          label: t('SIDEBAR.LABELS'),
          icon: 'i-lucide-tags',
          to: accountScopedRoute('labels_list'),
        },
        {
          name: 'Settings Custom Attributes',
          label: t('SIDEBAR.CUSTOM_ATTRIBUTES'),
          icon: 'i-lucide-code',
          to: accountScopedRoute('attributes_list'),
        },
        {
          name: 'Settings Automation',
          label: t('SIDEBAR.AUTOMATION'),
          icon: 'i-lucide-repeat',
          to: accountScopedRoute('automation_list'),
        },
        ...(isAdmin.value &&
        isFeatureEnabledonAccount.value(
          accountId.value,
          FEATURE_FLAGS.SALES_PIPELINE
        )
          ? [
              {
                name: 'Settings Sales Pipeline',
                label: t('SALES_PIPELINE.SETTINGS.TITLE'),
                icon: 'i-lucide-square-kanban',
                to: accountScopedRoute('settings_sales_pipeline'),
              },
            ]
          : []),
        {
          name: 'Settings Agent Bots',
          label: t('SIDEBAR.AGENT_BOTS'),
          icon: 'i-lucide-bot',
          to: accountScopedRoute('agent_bots'),
        },
        {
          name: 'Settings Copilot',
          label: t('SIDEBAR.COPILOT'),
          icon: 'i-woot-copilot',
          to: accountScopedRoute('copilot_settings_index'),
        },
        {
          name: 'Settings Macros',
          label: t('SIDEBAR.MACROS'),
          icon: 'i-lucide-zap',
          to: accountScopedRoute('macros_wrapper'),
        },
        {
          name: 'Settings Canned Responses',
          label: t('SIDEBAR.CANNED_RESPONSES'),
          icon: 'i-lucide-message-square-quote',
          to: accountScopedRoute('canned_list'),
        },
        {
          name: 'Settings Integrations',
          label: t('SIDEBAR.INTEGRATIONS'),
          icon: 'i-lucide-blocks',
          to: accountScopedRoute('settings_applications'),
        },
        ...(hasDataImport.value
          ? [
              {
                name: 'Settings Data',
                label: t('SIDEBAR.DATA'),
                icon: 'i-lucide-database',
                to: accountScopedRoute('settings_data_imports'),
              },
            ]
          : []),
        {
          name: 'Settings Audit Logs',
          label: t('SIDEBAR.AUDIT_LOGS'),
          icon: 'i-lucide-briefcase',
          to: accountScopedRoute('auditlogs_list'),
        },
        {
          name: 'Settings Custom Roles',
          label: t('SIDEBAR.CUSTOM_ROLES'),
          icon: 'i-lucide-shield-plus',
          to: accountScopedRoute('custom_roles_list'),
        },
        {
          name: 'Settings Sla',
          label: t('SIDEBAR.SLA'),
          icon: 'i-lucide-clock-alert',
          to: accountScopedRoute('sla_list'),
        },
        {
          name: 'Conversation Workflow',
          label: t('SIDEBAR.CONVERSATION_WORKFLOW'),
          icon: 'i-lucide-workflow',
          to: accountScopedRoute('conversation_workflow_index'),
        },
        ...(isAdmin.value && hasFlows.value
          ? [
              {
                name: 'Settings Flows',
                label: t('SIDEBAR.FLOWS'),
                icon: 'i-lucide-git-branch',
                to: accountScopedRoute('flows_index'),
              },
            ]
          : []),
        {
          name: 'Settings Business Rules',
          label: t('SIDEBAR.BUSINESS_RULES'),
          icon: 'i-lucide-shield-check',
          to: accountScopedRoute('business_rules_index'),
        },
        {
          name: 'Settings Security',
          label: t('SIDEBAR.SECURITY'),
          icon: 'i-lucide-shield',
          to: accountScopedRoute('security_settings_index'),
        },
        {
          name: 'Settings Billing',
          label: t('SIDEBAR.BILLING'),
          icon: 'i-lucide-credit-card',
          to: accountScopedRoute('billing_settings_index'),
        },
      ],
    }
  );

  return arrangeAiMenu(items, { t, canOpen: canOpenRoute }).map(item => ({
    ...item,
    children: groupSidebarChildren(
      item.name,
      item.children?.map(child => {
        const feature = resolveUpgradeFeature(child.to);
        return feature
          ? {
              ...child,
              showUpgrade: true,
            }
          : child;
      }),
      t
    ),
  }));
});
</script>

<template>
  <aside
    id="dashboard-sidebar"
    v-on-click-outside="[
      closeMobileSidebar,
      {
        ignore: [
          '#mobile-sidebar-launcher',
          '[data-popover-content]',
          '[data-dropdown-menu]',
          '[data-menu-popover]',
          '[data-organization-menu]',
          '[data-popover-backdrop]',
        ],
      },
    ]"
    :inert="isMobile && !isMobileSidebarOpen ? true : undefined"
    :aria-hidden="isMobile && !isMobileSidebarOpen ? true : undefined"
    class="motion-reduce:!transition-none bg-crm-menu-light dark:bg-crm-menu-dark font-inter flex flex-col text-sm pb-px fixed top-0 ltr:left-0 rtl:right-0 h-full z-40 w-[224px] md:w-auto md:relative md:flex-shrink-0 md:ltr:translate-x-0 md:rtl:translate-x-0 ltr:border-r rtl:border-l border-crm-menu-border dark:border-crm-menu-border-dark"
    :class="[
      {
        'shadow-lg md:shadow-none': isMobileSidebarOpen,
        'ltr:-translate-x-full rtl:translate-x-full': !isMobileSidebarOpen,
        'transition-transform duration-200 ease-out md:transition-[width]':
          !isResizing,
      },
    ]"
    :style="isMobile ? undefined : { width: `${sidebarWidth}px` }"
  >
    <section
      class="grid"
      :class="isEffectivelyCollapsed ? 'mt-3 mb-1 gap-1' : 'mt-2 mb-1 gap-1'"
    >
      <div
        class="flex min-w-0"
        :class="{
          'flex-col items-center gap-1': isEffectivelyCollapsed,
          'items-center gap-1': !isEffectivelyCollapsed,
        }"
      >
        <template v-if="isEffectivelyCollapsed">
          <SidebarAccountSwitcher
            class="w-full"
            is-collapsed
            @show-create-account-modal="emit('showCreateAccountModal')"
          />
        </template>
        <template v-else>
          <SidebarAccountSwitcher
            class="flex-1 min-w-0"
            @show-create-account-modal="emit('showCreateAccountModal')"
          />
        </template>
        <!-- Tapping outside closes the drawer; screen readers get a named way out. -->
        <button
          v-if="isMobile"
          id="sidebar-mobile-close"
          type="button"
          class="sr-only"
          @click="closeMobileSidebarFromHeader"
        >
          {{ t('SIDEBAR_PRESENTATION.CLOSE') }}
        </button>
      </div>
      <div
        class="flex items-center min-w-0"
        :class="isEffectivelyCollapsed ? 'flex-col gap-1' : 'gap-2 px-2.5'"
      >
        <RouterLink
          v-if="!isEffectivelyCollapsed"
          :to="{ name: 'search' }"
          :class="[SIDEBAR_FOCUS, CRM_RAISED_SURFACE, CRM_CONTROL_HEIGHT]"
          class="flex min-w-0 flex-1 gap-2 items-center px-2 rounded-ctl text-ctl text-crm-menu-text dark:text-crm-menu-text-dark"
        >
          <span
            class="flex-shrink-0 i-lucide-search size-[0.9375rem] text-n-ink-2"
          />
          <span class="min-w-0 flex-1 truncate text-start text-n-slate-11">
            {{ t('SIDEBAR_PRESENTATION.SEARCH') }}
          </span>
          <kbd
            :class="CRM_COUNTER_SURFACE"
            class="whitespace-nowrap pointer-events-none select-none"
          >
            {{ searchShortcut }}
          </kbd>
        </RouterLink>
        <RouterLink
          v-else
          v-sidebar-tooltip="{
            content: t('COMBOBOX.SEARCH_PLACEHOLDER'),
            always: true,
          }"
          :to="{ name: 'search' }"
          :class="[
            SIDEBAR_FOCUS,
            CRM_RAISED_SURFACE,
            SIDEBAR_COLLAPSED_CONTROL,
          ]"
          class="transition-colors duration-100 ease-out hover:bg-ctl-raised-hover"
          :aria-label="t('COMBOBOX.SEARCH_PLACEHOLDER')"
        >
          <span
            :class="SIDEBAR_COLLAPSED_ICON"
            class="i-lucide-search text-n-ink-2"
          />
        </RouterLink>
        <ComposeConversation align="start">
          <template #trigger="{ isOpen }">
            <Button
              v-sidebar-tooltip="{
                content: t('SIDEBAR_PRESENTATION.NEW_CONVERSATION'),
              }"
              icon="i-lucide-pen-line"
              color="slate"
              variant="solid"
              :aria-label="t('SIDEBAR_PRESENTATION.NEW_CONVERSATION')"
              class="!min-h-0 !min-w-0 !text-n-ink-2 [&>span]:!text-[0.9375rem]"
              :class="[
                isEffectivelyCollapsed && [
                  SIDEBAR_COLLAPSED_CONTROL,
                  '[&>span]:!size-4 [&>span]:!text-base',
                ],
                {
                  [CRM_CONTROL_SQUARE]: !isEffectivelyCollapsed,
                  '!bg-ctl-raised-hover': isOpen,
                },
              ]"
            />
          </template>
        </ComposeConversation>
      </div>
    </section>
    <nav
      ref="navigationRef"
      class="grid overflow-y-auto flex-grow pb-2 no-scrollbar min-w-0 min-h-0"
      :class="[
        !isEffectivelyCollapsed && navigationScrollbarClasses,
        isEffectivelyCollapsed ? 'px-1' : 'px-2',
      ]"
      @click="closeMobileSidebarOnLink"
    >
      <ul
        class="flex flex-col m-0 list-none min-w-0"
        :class="{ 'items-center gap-1': isEffectivelyCollapsed }"
      >
        <SidebarGroup
          v-for="item in menuItems"
          :key="item.name"
          v-bind="item"
          :section-label="sectionLabels[item.name]"
        />
      </ul>
    </nav>
    <section
      class="flex relative flex-col flex-shrink-0 gap-1 justify-between items-center"
    >
      <SidebarChangelogCard
        v-if="
          isOnChatwootCloud &&
          !isACustomBrandedInstance &&
          !isEffectivelyCollapsed
        "
      />
      <SidebarChangelogButton
        v-if="
          isOnChatwootCloud &&
          !isACustomBrandedInstance &&
          isEffectivelyCollapsed
        "
      />
      <ActivityButton
        :collapsed="!isMobile && sidebarWidth < 160"
        :class="isEffectivelyCollapsed ? '' : '-mx-1 w-[calc(100%+0.5rem)]'"
      />
      <div
        class="flex-shrink-0 flex w-full z-50 items-center"
        :class="
          isEffectivelyCollapsed
            ? 'flex-col justify-center gap-1 pb-1.5'
            : 'px-1 pt-2 pb-1.5 border-t border-n-weak gap-2 justify-between'
        "
      >
        <Button
          v-if="!isMobile"
          id="sidebar-collapse-toggle"
          v-sidebar-tooltip="{
            content: isEffectivelyCollapsed
              ? t('SIDEBAR_PRESENTATION.EXPAND')
              : t('SIDEBAR_PRESENTATION.COLLAPSE'),
          }"
          intent="tertiary"
          :icon="
            isEffectivelyCollapsed
              ? 'i-lucide-panel-left-open'
              : 'i-lucide-panel-left-close'
          "
          class="shrink-0 !min-h-0 !min-w-0 !text-n-ink-2 [&>span]:!text-[0.9375rem]"
          :class="[
            SIDEBAR_FOCUS,
            isEffectivelyCollapsed
              ? [
                  SIDEBAR_COLLAPSED_CONTROL,
                  '[&>span]:!size-4 [&>span]:!text-base',
                ]
              : 'order-last',
          ]"
          :aria-label="
            isEffectivelyCollapsed
              ? t('SIDEBAR_PRESENTATION.EXPAND')
              : t('SIDEBAR_PRESENTATION.COLLAPSE')
          "
          :aria-expanded="!isEffectivelyCollapsed"
          @click="onResizeHandleDoubleClick"
        />
        <SidebarProfileMenu
          :is-collapsed="isEffectivelyCollapsed"
          :is-sidebar-visible="!isMobile || isMobileSidebarOpen"
          @open-key-shortcut-modal="emit('openKeyShortcutModal')"
        />
      </div>
    </section>
    <!-- Resize Handle (desktop only) -->
    <div
      class="hidden md:block absolute top-0 h-full w-1 cursor-col-resize z-40 ltr:right-0 rtl:left-0 group"
      @mousedown="onResizeStart"
      @touchstart="onResizeStart"
      @dblclick="onResizeHandleDoubleClick"
    >
      <div
        class="absolute top-0 h-full w-px ltr:right-0 rtl:left-0 bg-transparent group-hover:bg-n-brand transition-colors"
        :class="{ 'bg-n-brand': isResizing }"
      />
    </div>
  </aside>
</template>
