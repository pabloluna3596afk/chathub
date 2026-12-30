<script setup>
import { computed, nextTick, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useElementSize, useMediaQuery } from '@vueuse/core';
import Button from 'dashboard/components-next/button/Button.vue';
import SearchInput from 'dashboard/components-next/input/SearchInput.vue';
import TeamIcon from 'dashboard/components-next/TeamIcon.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import SettingsFilterDropdown from 'dashboard/routes/dashboard/settings/components/SettingsFilterDropdown.vue';
import ListFilterPanel from './ListFilterPanel.vue';
import ListResponsiveFilterPanel from './ListResponsiveFilterPanel.vue';
import {
  emptyValue,
  hasValue,
  isNarrowing,
  selectedLabels,
  singleSelectedOption,
} from './filterState';

const props = defineProps({
  // Without a placeholder there is no search field.
  searchPlaceholder: { type: String, default: '' },
  searchLabel: { type: String, default: '' },
  // See filterState.js for the shape of each filter.
  filters: { type: Array, default: () => [] },
  // Records on screen. Leave it out when the server only gives the filtered total.
  count: { type: Number, default: null },
  // The whole list already counted: "5 replies".
  totalLabel: { type: String, default: '' },
  totalCount: { type: Number, default: null },
  hasFooter: { type: Boolean, default: false },
  contextFiltered: { type: Boolean, default: false },
  managedClear: { type: Boolean, default: false },
  compactFilters: { type: Boolean, default: false },
  responsiveFilters: { type: Boolean, default: false },
  preserveInlineFilters: { type: Boolean, default: false },
  resultLabel: { type: String, default: '' },
});
const emit = defineEmits(['filterChange', 'clear']);

const { t } = useI18n();
const searchQuery = defineModel('searchQuery', { type: String, default: '' });
const isMobile = useMediaQuery('(max-width: 767px)');

const root = ref(null);
const search = ref(null);
const mobilePanel = ref(null);
const filterExtra = ref(null);
const { width: filterExtraWidth } = useElementSize(filterExtra);
const isMoreOpen = ref(false);

const setFilters = computed(() =>
  props.filters.filter(filter => hasValue(filter) && filter.showChip !== false)
);
const unsetFilters = computed(() =>
  props.filters.filter(filter => !hasValue(filter))
);
const isFiltered = computed(
  () =>
    props.contextFiltered ||
    Boolean(searchQuery.value.trim()) ||
    props.filters.some(isNarrowing)
);
const usesPanel = computed(
  () =>
    !props.responsiveFilters &&
    (isMobile.value || props.compactFilters) &&
    props.filters.length >= (props.compactFilters ? 1 : 2)
);
const showCount = computed(
  () =>
    props.totalLabel &&
    (!props.hasFooter || (isFiltered.value && props.count !== null))
);
const countLabel = computed(() =>
  isFiltered.value && props.count !== null && props.totalLabel
    ? t('LIST_TOOLBAR.COUNT_FILTERED', {
        n: props.count,
        total: props.totalCount ?? props.totalLabel,
      })
    : props.totalLabel
);

// When the row is too narrow, the last filters without a value move to "More filters".
const collapsed = ref(0);
const wraps = ref(false);
const { width } = useElementSize(root);
const usesResponsivePanel = ref(false);
const collapsedFilters = computed(() =>
  (isMobile.value && !props.preserveInlineFilters) || !collapsed.value
    ? []
    : unsetFilters.value.slice(-collapsed.value)
);
const inlineFilters = computed(() =>
  props.filters.filter(filter => !collapsedFilters.value.includes(filter))
);
const overflows = () =>
  root.value && root.value.scrollWidth > root.value.clientWidth + 1;

let fitting = 0;
const fit = async () => {
  fitting += 1;
  const run = fitting;
  collapsed.value = 0;
  wraps.value = false;
  if (props.responsiveFilters && !props.preserveInlineFilters) {
    usesResponsivePanel.value = false;
    await nextTick();
    if (run === fitting)
      usesResponsivePanel.value = isMobile.value || overflows();
    return;
  }
  usesResponsivePanel.value = false;
  if (isMobile.value) {
    usesResponsivePanel.value = props.responsiveFilters;
    return;
  }
  await nextTick();
  while (
    run === fitting &&
    overflows() &&
    collapsed.value < unsetFilters.value.length
  ) {
    collapsed.value += 1;
    // Each step has to be drawn before it can be measured.
    // eslint-disable-next-line no-await-in-loop
    await nextTick();
  }
  if (run === fitting && overflows()) wraps.value = true;
};
watch(
  () => [
    width.value,
    filterExtraWidth.value,
    props.compactFilters,
    isMobile.value,
    countLabel.value,
    isFiltered.value,
    props.filters
      .map(filter => [filter.label, ...selectedLabels(filter)].join())
      .join('|'),
  ],
  fit,
  { flush: 'post', immediate: true }
);

const change = (key, value) => emit('filterChange', key, value);

const focusStart = async () => {
  await nextTick();
  // On a phone, focusing the field would open the keyboard.
  if (search.value && !isMobile.value) {
    search.value.focus({ preventScroll: true });
    return;
  }
  root.value
    ?.querySelector('[data-testid^="list-filters"], [data-testid^="filter-"]')
    ?.focus({ preventScroll: true });
};
const clearFromPanel = () => {
  if (!props.managedClear) searchQuery.value = '';
  emit('clear');
};
const clearAll = () => {
  clearFromPanel();
  focusStart();
};

// "Clear all" can also be pressed below the bar, in a message that goes away.
watch(
  isFiltered,
  async filtered => {
    if (filtered) return;
    // Who removed the last filter may be giving the focus back right now.
    await nextTick();
    if (document.activeElement === document.body) focusStart();
  },
  { flush: 'post' }
);

const removeFilter = filter => {
  change(filter.key, emptyValue(filter));
  focusStart();
};
const chipValue = filter => {
  const labels = selectedLabels(filter);
  return labels.length > 1
    ? t('LIST_TOOLBAR.MORE_VALUES', { first: labels[0], n: labels.length - 1 })
    : labels[0];
};
</script>

<template>
  <div
    ref="root"
    :role="searchPlaceholder ? 'search' : 'group'"
    :aria-label="searchPlaceholder ? undefined : $t('LIST_TOOLBAR.FILTERS')"
    class="flex w-full min-w-0 items-center gap-2 py-[3px]"
    :class="{
      'flex-wrap':
        (!responsiveFilters && isMobile) || wraps || usesResponsivePanel,
    }"
    data-testid="list-toolbar"
  >
    <div
      v-if="$slots.default"
      class="flex min-w-0 shrink-0 items-center gap-2 max-md:w-full max-md:flex-wrap"
    >
      <slot />
    </div>
    <SearchInput
      v-if="searchPlaceholder"
      ref="search"
      v-model="searchQuery"
      tall
      size="sm"
      :placeholder="searchPlaceholder"
      :aria-label="searchLabel || searchPlaceholder"
      class="!w-auto !min-w-[12.5rem] !max-w-80"
      :class="
        isMobile || usesResponsivePanel ? 'flex-1 basis-0' : 'shrink basis-80'
      "
    />
    <div
      v-if="responsiveFilters && filters.length"
      v-show="usesResponsivePanel"
      class="shrink-0"
    >
      <ListResponsiveFilterPanel
        ref="mobilePanel"
        :filters="filters"
        :result-label="resultLabel"
        @change="change"
        @clear="clearFromPanel"
      />
    </div>
    <ListFilterPanel
      v-if="usesPanel"
      ref="mobilePanel"
      :filters="filters"
      :all-filters="filters"
      :label="$t('LIST_TOOLBAR.FILTERS')"
      show-count
      @change="change"
    />
    <template v-if="!usesPanel && !usesResponsivePanel">
      <SettingsFilterDropdown
        v-for="filter in inlineFilters"
        :key="filter.key"
        :model-value="filter.value"
        :label="filter.label"
        :options="filter.options"
        :icon="filter.icon"
        :action-key="filter.key"
        :default-value="filter.defaultValue"
        :multiple="filter.multiple"
        :show-value="filter.showChip !== false"
        :truncate-value="!filter.persistent"
        @update:model-value="change(filter.key, $event)"
      />
      <ListFilterPanel
        v-if="collapsedFilters.length || isMoreOpen"
        v-model:open="isMoreOpen"
        :filters="collapsedFilters"
        :all-filters="filters"
        :label="
          $t(
            inlineFilters.length
              ? 'LIST_TOOLBAR.MORE_FILTERS'
              : 'LIST_TOOLBAR.FILTERS'
          )
        "
        @change="change"
      />
    </template>
    <div
      v-if="$slots.filterExtra"
      ref="filterExtra"
      class="flex shrink-0 items-center gap-2 empty:hidden"
    >
      <slot name="filterExtra" />
    </div>
    <div
      v-if="showCount || isFiltered"
      class="flex shrink-0 items-center gap-2"
    >
      <span
        v-if="showCount"
        role="status"
        class="whitespace-nowrap text-ctl tabular-nums text-n-slate-11"
        data-testid="list-count"
      >
        {{ countLabel }}
      </span>
      <Button
        v-if="isFiltered"
        intent="tertiary"
        size="sm"
        class="shrink-0 !px-2 !text-n-slate-11"
        data-testid="list-clear-all"
        @click="clearAll"
      >
        <span class="whitespace-nowrap">{{
          $t('LIST_TOOLBAR.CLEAR_ALL')
        }}</span>
      </Button>
    </div>
    <div
      v-if="(usesPanel || usesResponsivePanel) && setFilters.length"
      class="flex w-full flex-wrap items-center gap-1.5"
    >
      <span
        v-for="filter in setFilters"
        :key="filter.key"
        class="inline-flex min-h-6 min-w-0 max-w-full items-center rounded-full bg-n-blue-3 text-xs outline outline-1 -outline-offset-1 outline-n-blue-7"
        :class="{ 'pe-2': responsiveFilters && filter.persistent }"
      >
        <button
          type="button"
          class="relative inline-flex min-h-6 min-w-0 items-center gap-1 rounded-s-full border-0 pe-0.5 ps-2.5 text-xs focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand before:absolute before:inset-x-0 before:-inset-y-2 before:content-['']"
          :aria-label="
            $t('LIST_TOOLBAR.FILTER_VALUE', {
              name: filter.label,
              value: selectedLabels(filter).join(', '),
            })
          "
          @click="mobilePanel.openAt(filter.key)"
        >
          <TeamIcon
            v-if="singleSelectedOption(filter)?.team"
            :team="singleSelectedOption(filter).team"
          />
          <Icon
            v-else-if="
              filter.icon && filter.options.some(option => option.team)
            "
            :icon="filter.icon"
            class="size-3.5 shrink-0 text-n-slate-11"
          />
          <span class="shrink-0 text-n-slate-11">
            {{ $t('LIST_TOOLBAR.FILTER_NAME', { name: filter.label }) }}
          </span>
          <span
            class="min-w-0 font-medium text-n-blue-11"
            :class="filter.persistent ? 'break-words py-0.5' : 'truncate'"
          >
            {{ chipValue(filter) }}
          </span>
        </button>
        <button
          v-if="!responsiveFilters || !filter.persistent"
          type="button"
          class="relative flex h-6 w-6 shrink-0 items-center justify-center rounded-e-full border-0 p-0 text-n-blue-11 focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand before:absolute before:inset-x-0 before:-inset-y-2 before:content-['']"
          :aria-label="
            $t('LIST_TOOLBAR.REMOVE_FILTER', {
              name: filter.label,
              value: selectedLabels(filter).join(', '),
            })
          "
          :data-testid="`chip-${filter.key}-remove`"
          @click="removeFilter(filter)"
        >
          <span aria-hidden="true" class="i-lucide-x size-3" />
        </button>
      </span>
    </div>
  </div>
</template>
