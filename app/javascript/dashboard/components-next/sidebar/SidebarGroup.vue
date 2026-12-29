<script setup>
import {
  computed,
  onMounted,
  onUnmounted,
  watch,
  nextTick,
  ref,
  useId,
} from 'vue';
import { useSidebarContext, usePopoverState } from './provider';
import { useRoute, useRouter } from 'vue-router';
import Policy from 'dashboard/components/policy.vue';
import Icon from 'next/icon/Icon.vue';
import {
  SIDEBAR_FOCUS,
  CRM_RAISED_SURFACE,
  SIDEBAR_COLLAPSED_CONTROL,
  SIDEBAR_COLLAPSED_ICON,
} from './sidebarStyles';
import { useMapGetter } from 'dashboard/composables/store';
import SidebarGroupHeader from './SidebarGroupHeader.vue';
import SidebarUnreadBadge from './SidebarUnreadBadge.vue';
import SidebarGroupLeaf from './SidebarGroupLeaf.vue';
import SidebarSubGroup from './SidebarSubGroup.vue';
import SidebarGroupEmptyLeaf from './SidebarGroupEmptyLeaf.vue';
import SidebarCollapsedPopover from './SidebarCollapsedPopover.vue';
import { vSidebarTooltip } from './sidebarTooltip';

const props = defineProps({
  name: { type: String, required: true },
  label: { type: String, required: true },
  sectionLabel: { type: String, default: '' },
  icon: { type: [String, Object, Function], default: null },
  to: { type: Object, default: null },
  activeOn: { type: Array, default: () => [] },
  children: { type: Array, default: undefined },
  showBeta: { type: Boolean, default: false },
  getterKeys: { type: Object, default: () => ({}) },
  countLabel: { type: String, default: '' },
});
const childrenId = useId();
const collapsedCount = useMapGetter(props.getterKeys.count);
const countTone = useMapGetter(props.getterKeys.countTone);
const collapsedIcon = computed(() =>
  typeof props.icon === 'string' ? props.icon.split(' ')[0] : props.icon
);

const {
  expandedItem,
  setExpandedItem,
  resolvePath,
  resolvePermissions,
  resolveFeatureFlag,
  isAllowed,
  isCollapsed,
  isMobile,
  isResizing,
} = useSidebarContext();

const {
  activePopover,
  setActivePopover,
  closeActivePopover,
  scheduleClose,
  cancelClose,
} = usePopoverState();

const navigableChildren = computed(() => {
  return props.children?.flatMap(child => child.children || child) || [];
});

const route = useRoute();
const router = useRouter();
const isExpanded = computed(() => expandedItem.value === props.name);
const isExpandable = computed(() => props.children);
const hasChildren = computed(
  () => Array.isArray(props.children) && props.children.length > 0
);

// Use shared popover state - only one popover can be open at a time
const isPopoverOpen = computed(() => activePopover.value === props.name);
const triggerRef = ref(null);
const childrenList = ref(null);
const collapsedPopover = ref(null);
const triggerRect = ref({ top: 0, left: 0, bottom: 0, right: 0 });
// The sort dropdown teleports outside the popover; keep the popover open while
// it is showing so moving the cursor onto it does not close everything.
const isSortMenuOpen = ref(false);

const openPopover = () => {
  if (triggerRef.value) {
    const rect = triggerRef.value.getBoundingClientRect();
    triggerRect.value = {
      top: rect.top,
      left: rect.left,
      bottom: rect.bottom,
      right: rect.right,
    };
  }
  setActivePopover(props.name);
};

const closePopover = (restoreFocus = false) => {
  if (activePopover.value === props.name) {
    closeActivePopover();
    if (restoreFocus) triggerRef.value.querySelector('a,button').focus();
  }
};

const openPopoverFromKeyboard = async () => {
  if (!hasChildren.value) return;
  openPopover();
  await nextTick();
  collapsedPopover.value.focusFirst();
};

const handleMouseEnter = () => {
  if (!hasChildren.value || isResizing.value) return;
  cancelClose();
  openPopover();
};

const handleMouseLeave = () => {
  if (!hasChildren.value || isSortMenuOpen.value) return;
  scheduleClose(200);
};

const handlePopoverMouseEnter = () => {
  cancelClose();
};

const handlePopoverMouseLeave = () => {
  if (isSortMenuOpen.value) return;
  scheduleClose(100);
};

const handleSortToggle = isOpen => {
  isSortMenuOpen.value = isOpen;
  cancelClose();
};

// Close popover when mouse leaves the window
const handleWindowBlur = () => {
  closeActivePopover();
};

const hasAccessibleSubChildren = child => {
  return child.children?.some(
    subChild => subChild.to && isAllowed(subChild.to)
  );
};

const visibleChildren = computed(() => {
  if (!hasChildren.value) return [];

  return props.children.filter(child => {
    if (child.children) return hasAccessibleSubChildren(child);

    return child.to && isAllowed(child.to);
  });
});

const accessibleItems = computed(() => {
  if (!hasChildren.value) return [];

  return visibleChildren.value
    .flatMap(child => child.children || child)
    .filter(child => child.to && isAllowed(child.to));
});

const hasAccessibleChildren = computed(() => {
  return visibleChildren.value.length > 0;
});

const isActive = computed(() => {
  if (props.to) {
    if (route.path === resolvePath(props.to)) return true;

    return props.activeOn.includes(route.name);
  }

  return false;
});

// We could use the RouterLink isActive too, but our routes are not always
// nested correctly, so we need to check the active state ourselves
// TODO: Audit the routes and fix the nesting and remove this
const activeChild = computed(() => {
  const pathSame = navigableChildren.value.find(
    child => child.to && route.path === resolvePath(child.to)
  );
  if (pathSame) return pathSame;

  // Rank the activeOn Prop higher than the path match
  // There will be cases where the path name is the same but the params are different
  // So we need to rank them based on the params
  // For example, contacts segment list in the sidebar effectively has the same name
  // But the params are different
  const activeOnPages = navigableChildren.value.filter(child =>
    child.activeOn?.includes(route.name)
  );

  if (activeOnPages.length > 0) {
    const rankedPage = activeOnPages.find(child => {
      return Object.keys(child.to.params)
        .map(key => {
          return String(child.to.params[key]) === String(route.params[key]);
        })
        .every(match => match);
    });

    // If there is no ranked page, return the first activeOn page anyway
    // Since this takes higher precedence over the path match
    // This is not perfect, ideally we should rank each route based on all the techniques
    // and then return the highest ranked one
    // But this is good enough for now
    return rankedPage ?? activeOnPages[0];
  }

  return navigableChildren.value.find(child => {
    if (!child.to) return false;
    const childPath = resolvePath(child.to);
    return route.path === childPath || route.path.startsWith(`${childPath}/`);
  });
});

const hasActiveChild = computed(() => {
  return activeChild.value !== undefined;
});

// Groups that only hold children link to their first accessible child
const linkTo = computed(
  () => props.to ?? accessibleItems.value.find(child => !child.showUpgrade)?.to
);
let manuallyClosedPath;

const toggleTrigger = () => {
  manuallyClosedPath = isExpanded.value ? route.fullPath : undefined;
  if (!hasChildren.value && props.to) {
    router.push(props.to);
  } else if (
    hasAccessibleChildren.value &&
    !isExpanded.value &&
    !hasActiveChild.value &&
    !isMobile.value
  ) {
    // if not already expanded, navigate to the first child
    const firstItem = accessibleItems.value.find(child => !child.showUpgrade);
    if (firstItem) router.push(firstItem.to);
  }
  setExpandedItem(props.name);
  // On mobile a tap on a group only unfolds it (navigating would close the
  // drawer), so bring its options into view when the group sits at the bottom.
  if (isMobile.value && isExpanded.value) {
    nextTick(() =>
      childrenList.value?.parentElement.scrollIntoView?.({
        behavior: 'smooth',
        block: 'start',
      })
    );
  }
};

let isUnmounted = false;
onMounted(async () => {
  await nextTick();
  if (isUnmounted) return;
  if (hasActiveChild.value && !isExpanded.value) {
    setExpandedItem(props.name);
  }
  window.addEventListener('blur', handleWindowBlur);
  document.addEventListener('mouseleave', handleWindowBlur);
});

onUnmounted(() => {
  isUnmounted = true;
  window.removeEventListener('blur', handleWindowBlur);
  document.removeEventListener('mouseleave', handleWindowBlur);
});

watch(
  [() => route.fullPath, hasActiveChild],
  ([path, active], [previousPath]) => {
    if (path !== previousPath) manuallyClosedPath = undefined;
    if (active && !isExpanded.value && manuallyClosedPath !== path)
      setExpandedItem(props.name);
  }
);
</script>

<!-- eslint-disable-next-line vue/no-root-v-if -->
<template>
  <Policy
    v-if="!hasChildren || hasAccessibleChildren"
    :permissions="resolvePermissions(to)"
    :feature-flag="resolveFeatureFlag(to)"
    as="li"
    class="grid text-sm cursor-pointer select-none min-w-0"
  >
    <p
      v-if="sectionLabel && !isCollapsed"
      class="mb-1 px-2.5 text-[0.71875rem] font-medium leading-4 text-crm-menu-muted dark:text-crm-menu-muted-dark"
      :class="name === 'Inbox' ? 'mt-1' : 'mt-4'"
    >
      {{ sectionLabel }}
    </p>
    <!-- Collapsed State -->
    <template v-if="isCollapsed">
      <div
        ref="triggerRef"
        class="relative"
        @mouseenter="handleMouseEnter"
        @mouseleave="handleMouseLeave"
      >
        <component
          :is="linkTo ? 'router-link' : 'button'"
          v-sidebar-tooltip="{
            content: countLabel || label,
            always: !hasChildren,
          }"
          :to="linkTo"
          type="button"
          class="relative"
          :class="[
            SIDEBAR_FOCUS,
            SIDEBAR_COLLAPSED_CONTROL,
            (isActive || hasActiveChild) && CRM_RAISED_SURFACE,
            {
              'text-n-brand': isActive || hasActiveChild,
              'text-n-slate-11 hover:bg-n-alpha-2':
                !isActive && !hasActiveChild,
            },
          ]"
          :aria-label="countLabel || label"
          :aria-current="isActive || hasActiveChild ? 'page' : undefined"
          :aria-haspopup="hasChildren ? 'menu' : undefined"
          :aria-expanded="hasChildren ? isPopoverOpen : undefined"
          @keydown.down.prevent="openPopoverFromKeyboard"
        >
          <Icon
            v-if="icon"
            :icon="collapsedIcon"
            :class="SIDEBAR_COLLAPSED_ICON"
          />
          <SidebarUnreadBadge
            v-if="collapsedCount"
            :count="collapsedCount"
            :tone="countTone || 'default'"
            class="absolute -top-1.5 -end-2 pointer-events-none !text-[0.625rem] !px-0.5 !min-w-3.5 !h-3.5 !leading-3"
          />
        </component>
        <SidebarCollapsedPopover
          v-if="hasChildren && isPopoverOpen"
          ref="collapsedPopover"
          :name="name"
          :label="label"
          :children="children"
          :active-child="activeChild"
          :trigger-rect="triggerRect"
          @close="closePopover"
          @mouseenter="handlePopoverMouseEnter"
          @mouseleave="handlePopoverMouseLeave"
          @sort-toggle="handleSortToggle"
        />
      </div>
    </template>
    <!-- Expanded State -->
    <template v-else>
      <SidebarGroupHeader
        :icon
        :name
        :label
        :to="linkTo"
        :getter-keys="getterKeys"
        :count-label="countLabel"
        :show-beta="showBeta"
        :is-active="isActive || (hasActiveChild && !isExpanded)"
        :has-active-child="hasActiveChild && isExpanded"
        :expandable="hasChildren"
        :is-expanded="isExpanded"
        :controls-id="childrenId"
        @toggle="toggleTrigger"
      />
      <ul
        v-if="hasChildren"
        v-show="isExpanded"
        :id="childrenId"
        ref="childrenList"
        class="grid m-0 ms-[1.09375rem] ps-[0.4375rem] border-s border-crm-menu-group-line dark:border-crm-menu-group-line-dark list-none min-w-0"
      >
        <template v-for="child in visibleChildren" :key="child.name">
          <SidebarSubGroup
            v-if="child.children"
            :name="`${name}:${child.name}`"
            :label="child.label"
            :children="child.children"
            :collapsible="child.collapsible"
            :nested="child.nested"
            :icon="child.icon"
            :is-expanded="isExpanded"
            :active-child="activeChild"
            :sort-options="child.sortOptions"
            :active-sort="child.activeSort"
            @update-sort="child.onSortChange"
          />
          <SidebarGroupLeaf
            v-else-if="isAllowed(child.to)"
            v-show="isExpanded"
            v-bind="child"
            :active="activeChild?.name === child.name"
          />
        </template>
      </ul>
      <ul v-else-if="isExpandable && isExpanded">
        <SidebarGroupEmptyLeaf />
      </ul>
    </template>
  </Policy>
</template>
