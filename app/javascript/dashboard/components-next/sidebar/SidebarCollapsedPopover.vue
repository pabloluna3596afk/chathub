<script setup>
import { vSidebarTooltip } from './sidebarTooltip';
import { computed, ref, onMounted, nextTick, isVNode } from 'vue';
import {
  onClickOutside,
  useEventListener,
  useResizeObserver,
} from '@vueuse/core';
import { useRouter } from 'vue-router';
import { useSidebarContext } from './provider';
import { useMapGetter } from 'dashboard/composables/store';
import Icon from 'next/icon/Icon.vue';
import SidebarUpgradeBadge from './SidebarUpgradeBadge.vue';
import {
  SIDEBAR_FOCUS,
  SIDEBAR_ROW,
  SIDEBAR_ICON,
  CRM_RAISED_SURFACE,
} from './sidebarStyles';
import { CHAT_ACTION_MENU_CLASS } from 'dashboard/helper/chatActionMenu';
import {
  SIDEBAR_VISIBLE_ITEM_LIMIT,
  getVisibleSidebarItems,
} from './sidebarLists';
import { LOCAL_STORAGE_KEYS } from 'dashboard/constants/localStorage';
import { LocalStorage } from 'shared/helpers/localStorage';
import { useSidebarScrollbar } from './useSidebarScrollbar';
import TeleportWithDirection from 'dashboard/components-next/TeleportWithDirection.vue';
import SidebarUnreadBadge from './SidebarUnreadBadge.vue';
import SidebarSortMenu from './SidebarSortMenu.vue';
import { useWhatsAppTemplateSync } from 'dashboard/composables/useWhatsAppTemplateSync';

const props = defineProps({
  label: { type: String, required: true },
  name: { type: String, default: '' },
  children: { type: Array, default: () => [] },
  activeChild: { type: Object, default: undefined },
  triggerRect: { type: Object, default: () => ({ top: 0, left: 0 }) },
});

const emit = defineEmits(['close', 'mouseenter', 'mouseleave', 'sortToggle']);

const router = useRouter();
const { isAllowed, sidebarWidth, showUpgradeText } = useSidebarContext();
const {
  isSyncing: isTemplateSyncing,
  canSync: canSyncTemplates,
  syncTemplates,
} = useWhatsAppTemplateSync();

const onTemplateSyncClick = event => {
  event.preventDefault();
  event.stopPropagation();
  syncTemplates();
};

const getAccessibleSubChildren = children =>
  children.filter(c => isAllowed(c.to));
const accountId = useMapGetter('getCurrentAccountId');
const expandedListsKey = LOCAL_STORAGE_KEYS.SIDEBAR_EXPANDED_LISTS;
const expandedLists = ref(LocalStorage.get(expandedListsKey) || {});
const listKey = child => `${accountId.value}:${props.name}:${child.name}`;
const showAllItems = child => expandedLists.value[listKey(child)] === true;
const toggleShowAll = child => {
  LocalStorage.updateJsonStore(
    expandedListsKey,
    listKey(child),
    !showAllItems(child)
  );
  expandedLists.value = LocalStorage.get(expandedListsKey);
};
const displayedSubChildren = child =>
  getVisibleSidebarItems(
    getAccessibleSubChildren(child.children),
    props.activeChild?.name,
    showAllItems(child) || child.nested
  );
const expandedSubGroup = ref(null);
const popoverRef = ref(null);
const scrollListRef = ref(null);
const scrollbarClasses = useSidebarScrollbar(scrollListRef);
const focusableItems = () =>
  [
    ...popoverRef.value.querySelectorAll('button:not([disabled]), a[href]'),
  ].filter(element => element.getClientRects().length);
const focusFirst = () => {
  focusableItems()[0].focus();
};
defineExpose({ focusFirst });
const onKeydown = event => {
  if (event.key === 'Escape') {
    event.preventDefault();
    event.stopPropagation();
    emit('close', true);
  } else if (['ArrowDown', 'ArrowUp', 'Home', 'End'].includes(event.key)) {
    event.preventDefault();
    const items = focusableItems();
    const index = items.indexOf(document.activeElement);
    let target =
      (index + (event.key === 'ArrowDown' ? 1 : -1) + items.length) %
      items.length;
    if (event.key === 'Home') target = 0;
    if (event.key === 'End') target = items.length - 1;
    items[target].focus();
  }
};
const topPosition = ref(0);
const POPOVER_VIEWPORT_PADDING = 20;
const updatePosition = () => {
  if (!popoverRef.value) return;
  const maximumTop =
    window.innerHeight -
    popoverRef.value.offsetHeight -
    POPOVER_VIEWPORT_PADDING;
  topPosition.value = Math.max(
    POPOVER_VIEWPORT_PADDING,
    Math.min(props.triggerRect.top, maximumTop)
  );
};
useResizeObserver(popoverRef, updatePosition);
useEventListener(window, 'resize', updatePosition);
const isRTL = useMapGetter('accounts/isRTL');
const skipTransition = ref(true);

const toggleSubGroup = name => {
  expandedSubGroup.value = expandedSubGroup.value === name ? null : name;
};

const handleSortToggle = isSortOpen => {
  emit('sortToggle', isSortOpen);
};

onClickOutside(popoverRef, () => emit('close'), {
  ignore: ['[data-popover-content]'],
});

const navigateAndClose = to => {
  router.push(to);
  emit('close');
};

const isActive = child => props.activeChild?.name === child.name;

const renderIcon = icon => ({
  component: typeof icon === 'object' ? icon : Icon,
  props: typeof icon === 'string' ? { icon } : null,
});

const shouldRenderComponent = child => {
  return typeof child.component === 'function' || isVNode(child.component);
};

const transition = computed(() =>
  skipTransition.value
    ? {}
    : {
        enterActiveClass:
          'transition-all duration-200 ease-out motion-reduce:transition-none',
        enterFromClass: 'opacity-0 -translate-y-2 max-h-0',
        enterToClass: 'opacity-100 translate-y-0 max-h-96',
        leaveActiveClass:
          'transition-all duration-150 ease-in motion-reduce:transition-none',
        leaveFromClass: 'opacity-100 translate-y-0 max-h-96',
        leaveToClass: 'opacity-0 -translate-y-2 max-h-0',
      }
);

const accessibleChildren = computed(() => {
  return props.children.flatMap(child => {
    if (!child.children) return child.to && isAllowed(child.to) ? child : [];
    const subChildren = getAccessibleSubChildren(child.children);
    if (!subChildren.length) return [];
    // Fixed sections stay open, so their items are listed under a heading.
    return child.isSection
      ? [
          { name: child.name, label: child.label, isHeading: true },
          ...subChildren,
        ]
      : child;
  });
});

onMounted(async () => {
  await nextTick();

  // Auto-expand subgroup if active child is inside it
  if (props.activeChild) {
    const parentGroup = props.children.find(child =>
      child.children?.some(subChild => subChild.name === props.activeChild.name)
    );
    if (parentGroup) {
      expandedSubGroup.value = parentGroup.name;
      // Wait for the subgroup expansion to render before measuring height
      await nextTick();
    }
  }

  updatePosition();

  await nextTick();
  skipTransition.value = false;
});
</script>

<template>
  <TeleportWithDirection>
    <div
      ref="popoverRef"
      data-popover-content
      class="fixed z-[100] min-w-[200px] max-w-[280px] flex flex-col max-h-[calc(100dvh-2.5rem)]"
      :style="{
        [isRTL ? 'right' : 'left']: `${sidebarWidth + 8}px`,
        top: `${topPosition}px`,
      }"
      @keydown="onKeydown"
      @mouseenter="emit('mouseenter')"
      @mouseleave="emit('mouseleave')"
    >
      <div
        :class="CHAT_ACTION_MENU_CLASS"
        class="!w-56 !min-w-0 min-h-0 max-h-full flex flex-col"
      >
        <div
          class="px-2.5 py-1.5 text-xs font-medium text-crm-menu-muted dark:text-crm-menu-muted-dark border-b border-n-weak mb-1 shrink-0"
        >
          {{ label }}
        </div>
        <ul
          ref="scrollListRef"
          class="m-0 p-0 list-none min-h-0 overflow-y-auto no-scrollbar"
          :class="scrollbarClasses"
        >
          <template v-for="child in accessibleChildren" :key="child.name">
            <li
              v-if="child.isHeading"
              class="mt-1 flex min-h-[1.375rem] items-center px-2.5 text-xs text-crm-menu-muted dark:text-crm-menu-muted-dark"
            >
              <span class="truncate">{{ child.label }}</span>
            </li>
            <!-- SubGroup with children -->
            <li
              v-else-if="child.children"
              class="group/sidebar-section relative"
            >
              <div
                class="flex items-center rounded-lg text-n-slate-11 hover:bg-n-alpha-2 transition-colors duration-150 ease-out"
              >
                <button
                  class="flex-1"
                  :class="[
                    SIDEBAR_FOCUS,
                    SIDEBAR_ROW,
                    isActive(child) &&
                      '!text-crm-menu-strong dark:!text-crm-menu-strong-dark [&>span:first-child]:text-n-brand',
                  ]"
                  :aria-expanded="expandedSubGroup === child.name"
                  @click="toggleSubGroup(child.name)"
                >
                  <Icon
                    v-if="child.icon"
                    :icon="child.icon"
                    :class="SIDEBAR_ICON"
                  />
                  <span class="flex-1 truncate">{{ child.label }}</span>
                  <Icon
                    :icon="
                      expandedSubGroup === child.name
                        ? 'i-lucide-chevron-down'
                        : 'i-lucide-chevron-right'
                    "
                    class="size-3.5 shrink-0"
                  />
                </button>
                <div
                  v-if="
                    child.sortOptions?.length && expandedSubGroup === child.name
                  "
                  class="flex flex-shrink-0 items-center gap-1 pe-2"
                >
                  <SidebarSortMenu
                    :active-sort="child.activeSort"
                    :options="child.sortOptions"
                    :open-on-hover="false"
                    @sort="child.onSortChange"
                    @toggle="handleSortToggle"
                  />
                </div>
              </div>
              <Transition v-bind="transition">
                <ul
                  v-if="expandedSubGroup === child.name"
                  class="m-0 p-0 list-none ltr:pl-4 rtl:pr-4 mt-1 overflow-hidden"
                >
                  <li
                    v-for="subChild in displayedSubChildren(child)"
                    :key="subChild.name"
                    class="list-none"
                  >
                    <button
                      v-sidebar-tooltip="{}"
                      class="motion-reduce:transition-none"
                      :class="[
                        SIDEBAR_FOCUS,
                        SIDEBAR_ROW,
                        isActive(subChild) && CRM_RAISED_SURFACE,
                        {
                          '!text-crm-menu-strong dark:!text-crm-menu-strong-dark':
                            isActive(subChild),
                          'text-n-slate-11 hover:bg-n-alpha-2':
                            !isActive(subChild),
                        },
                      ]"
                      data-test-id="collapsed-sidebar-leaf"
                      @click="navigateAndClose(subChild.to)"
                    >
                      <component
                        :is="subChild.component"
                        v-if="shouldRenderComponent(subChild)"
                        v-bind="{
                          label: subChild.label,
                          icon: subChild.icon,
                          active: isActive(subChild),
                          badgeCount: subChild.badgeCount,
                        }"
                      />
                      <template v-else>
                        <component
                          :is="renderIcon(subChild.icon).component"
                          v-if="subChild.icon"
                          v-bind="renderIcon(subChild.icon).props"
                          :class="SIDEBAR_ICON"
                        />
                        <span class="flex-1 truncate">{{
                          subChild.label
                        }}</span>
                        <SidebarUnreadBadge
                          :count="subChild.badgeCount"
                          :tone="subChild.badgeTone"
                        />
                      </template>
                    </button>
                  </li>
                  <li
                    v-if="
                      !child.nested &&
                      getAccessibleSubChildren(child.children).length >
                        SIDEBAR_VISIBLE_ITEM_LIMIT
                    "
                  >
                    <button
                      type="button"
                      :class="[SIDEBAR_ROW, SIDEBAR_FOCUS]"
                      :aria-expanded="showAllItems(child)"
                      @click="toggleShowAll(child)"
                    >
                      <Icon icon="i-lucide-ellipsis" :class="SIDEBAR_ICON" />
                      <span class="truncate">{{
                        showAllItems(child)
                          ? $t('SIDEBAR_PRESENTATION.SHOW_LESS')
                          : $t('SIDEBAR_PRESENTATION.SHOW_ALL', {
                              count: getAccessibleSubChildren(child.children)
                                .length,
                            })
                      }}</span>
                    </button>
                  </li>
                </ul>
              </Transition>
            </li>
            <!-- Direct child item -->
            <li v-else class="list-none">
              <div
                class="flex items-center gap-1 rounded-md text-sm motion-reduce:transition-none"
                :class="[isActive(child) && CRM_RAISED_SURFACE]"
              >
                <button
                  class="flex-1"
                  :class="[
                    SIDEBAR_FOCUS,
                    SIDEBAR_ROW,
                    isActive(child) &&
                      '!text-crm-menu-strong dark:!text-crm-menu-strong-dark [&>span:first-child]:text-n-brand',
                  ]"
                  @click="navigateAndClose(child.to)"
                >
                  <component
                    :is="child.component"
                    v-if="shouldRenderComponent(child)"
                    v-bind="{
                      label: child.label,
                      icon: child.icon,
                      active: isActive(child),
                      badgeCount: child.badgeCount,
                    }"
                  />
                  <template v-else>
                    <component
                      :is="renderIcon(child.icon).component"
                      v-if="child.icon"
                      v-bind="renderIcon(child.icon).props"
                      :class="SIDEBAR_ICON"
                    />
                    <span class="flex-1 truncate">{{ child.label }}</span>
                    <SidebarUpgradeBadge
                      v-if="child.showUpgrade"
                      :show-text="showUpgradeText"
                    />
                    <SidebarUnreadBadge
                      :count="child.badgeCount"
                      :tone="child.badgeTone"
                    />
                  </template>
                </button>
                <button
                  v-if="child.showTemplateSync && !shouldRenderComponent(child)"
                  v-sidebar-tooltip="{
                    content: $t('WHATSAPP_TEMPLATE_MGMT.SYNC_TEMPLATES'),
                    always: true,
                  }"
                  :class="SIDEBAR_FOCUS"
                  type="button"
                  class="flex size-6 flex-shrink-0 items-center justify-center rounded-md me-1.5 text-n-slate-11 hover:bg-n-alpha-2 focus-visible:bg-n-alpha-2 focus-visible:outline-none disabled:opacity-40 disabled:pointer-events-none"
                  :disabled="!canSyncTemplates || isTemplateSyncing"
                  :aria-label="$t('WHATSAPP_TEMPLATE_MGMT.SYNC_TEMPLATES')"
                  @click="onTemplateSyncClick"
                >
                  <span
                    class="i-lucide-refresh-cw size-4 flex-shrink-0"
                    :class="{ 'animate-spin': isTemplateSyncing }"
                  />
                </button>
              </div>
            </li>
          </template>
        </ul>
      </div>
    </div>
  </TeleportWithDirection>
</template>
