<script setup>
import { computed, ref, watch } from 'vue';
import { useEventListener } from '@vueuse/core';
import { useMapGetter } from 'dashboard/composables/store';
import { LOCAL_STORAGE_KEYS } from 'dashboard/constants/localStorage';
import { LocalStorage } from 'shared/helpers/localStorage';
import Icon from 'next/icon/Icon.vue';
import { useI18n } from 'vue-i18n';
import { SIDEBAR_ROW, SIDEBAR_ICON, SIDEBAR_FOCUS } from './sidebarStyles';
import SidebarGroupLeaf from './SidebarGroupLeaf.vue';
import SidebarGroupSeparator from './SidebarGroupSeparator.vue';

import { useSidebarContext } from './provider';
import {
  SIDEBAR_VISIBLE_ITEM_LIMIT as VISIBLE_ITEM_LIMIT,
  getVisibleSidebarItems,
} from './sidebarLists';

const props = defineProps({
  name: { type: String, required: true },
  isExpanded: { type: Boolean, default: false },
  label: { type: String, required: true },
  children: { type: Array, default: undefined },
  activeChild: { type: Object, default: undefined },
  sortOptions: { type: Array, default: () => [] },
  activeSort: { type: String, default: '' },
  collapsible: { type: Boolean, default: false },
  // A group inside another one: its items step in 12px and are never cut
  // short with "show all".
  nested: { type: Boolean, default: false },
  icon: { type: [String, Object], default: null },
});

const emit = defineEmits(['update-sort']);

const { isAllowed } = useSidebarContext();
const { t } = useI18n();
const expandedListsKey = LOCAL_STORAGE_KEYS.SIDEBAR_EXPANDED_LISTS;
const expandedLists = ref(LocalStorage.get(expandedListsKey) || {});
const accountId = useMapGetter('getCurrentAccountId');

const minimizedSectionsKey = LOCAL_STORAGE_KEYS.SIDEBAR_MINIMIZED_SECTIONS;

const getMinimizedSections = () => {
  const minimizedSections = LocalStorage.get(minimizedSectionsKey);
  return minimizedSections &&
    typeof minimizedSections === 'object' &&
    !Array.isArray(minimizedSections)
    ? minimizedSections
    : {};
};

const minimizedSections = ref(getMinimizedSections());
const storageKey = computed(() =>
  accountId.value ? `${accountId.value}:${props.name}` : props.name
);
const isSubGroupExpanded = computed(
  () =>
    !props.collapsible || minimizedSections.value[storageKey.value] === false
);
const hasActiveChild = computed(() =>
  props.children.some(child => child.name === props.activeChild?.name)
);

const accessibleItems = computed(() =>
  props.children.filter(child => {
    return child.to && isAllowed(child.to);
  })
);

const hasAccessibleItems = computed(() => {
  return accessibleItems.value.length > 0;
});

const showAll = computed(() => expandedLists.value[storageKey.value] === true);
const displayedItems = computed(() =>
  getVisibleSidebarItems(
    accessibleItems.value,
    props.activeChild?.name,
    showAll.value || !props.collapsible || props.nested
  )
);
const toggleShowAll = () => {
  LocalStorage.updateJsonStore(
    expandedListsKey,
    storageKey.value,
    !showAll.value
  );
  expandedLists.value = LocalStorage.get(expandedListsKey);
};

const toggleSubGroup = () => {
  if (!props.collapsible) return;

  if (isSubGroupExpanded.value) {
    LocalStorage.updateJsonStore(minimizedSectionsKey, storageKey.value, true);
  } else {
    LocalStorage.updateJsonStore(minimizedSectionsKey, storageKey.value, false);
  }

  minimizedSections.value = getMinimizedSections();
};

const expandSubGroupOnActiveChild = () => {
  if (!props.collapsible || !hasActiveChild.value || isSubGroupExpanded.value) {
    return;
  }

  LocalStorage.updateJsonStore(minimizedSectionsKey, storageKey.value, false);
  minimizedSections.value = getMinimizedSections();
};

const shouldShowItem = child => {
  return (
    isSubGroupExpanded.value &&
    (props.isExpanded || props.activeChild?.name === child.name)
  );
};

useEventListener(window, 'storage', event => {
  if (event.key === minimizedSectionsKey) {
    minimizedSections.value = getMinimizedSections();
  }
  if (event.key === expandedListsKey)
    expandedLists.value = LocalStorage.get(expandedListsKey) || {};
});

watch(
  [() => props.activeChild?.name, storageKey],
  expandSubGroupOnActiveChild,
  {
    immediate: true,
  }
);
</script>

<template>
  <li v-if="hasAccessibleItems" class="group/sidebar-section min-w-0 list-none">
    <!-- A nested group is a row like its siblings; the others are headings. -->
    <button
      v-if="nested"
      v-show="isExpanded"
      type="button"
      :aria-expanded="isSubGroupExpanded"
      :class="[
        SIDEBAR_FOCUS,
        SIDEBAR_ROW,
        hasActiveChild &&
          '!text-crm-menu-strong dark:!text-crm-menu-strong-dark font-medium',
      ]"
      @click.stop="toggleSubGroup"
    >
      <Icon
        v-if="icon"
        :icon="icon"
        :class="[SIDEBAR_ICON, hasActiveChild && 'text-n-brand']"
      />
      <span class="flex-1 truncate text-start">{{ label }}</span>
      <span
        class="size-3 shrink-0 text-crm-menu-muted dark:text-crm-menu-muted-dark"
        :class="
          isSubGroupExpanded
            ? 'i-lucide-chevron-down'
            : 'i-lucide-chevron-right rtl:rotate-180'
        "
        aria-hidden="true"
      />
    </button>
    <SidebarGroupSeparator
      v-else
      v-show="isExpanded"
      :label
      :collapsible
      :is-expanded="isSubGroupExpanded"
      :sort-options="sortOptions"
      :active-sort="activeSort"
      class="mt-0.5"
      @toggle="toggleSubGroup"
      @update-sort="sortBy => emit('update-sort', sortBy)"
    />
    <ul
      v-show="isSubGroupExpanded"
      class="m-0 min-w-0 list-none p-0"
      :class="{ 'ltr:ps-3 rtl:pe-3': nested }"
    >
      <SidebarGroupLeaf
        v-for="child in displayedItems"
        v-show="shouldShowItem(child)"
        v-bind="child"
        :key="child.name"
        :active="activeChild?.name === child.name"
      />
      <li
        v-if="
          collapsible &&
          !nested &&
          accessibleItems.length > VISIBLE_ITEM_LIMIT &&
          isExpanded
        "
      >
        <button
          type="button"
          :class="[SIDEBAR_ROW, SIDEBAR_FOCUS]"
          :aria-expanded="showAll"
          @click="toggleShowAll"
        >
          <Icon icon="i-lucide-ellipsis" :class="SIDEBAR_ICON" />
          <span class="truncate">{{
            showAll
              ? t('SIDEBAR_PRESENTATION.SHOW_LESS')
              : t('SIDEBAR_PRESENTATION.SHOW_ALL', {
                  count: accessibleItems.length,
                })
          }}</span>
        </button>
      </li>
    </ul>
  </li>
</template>
