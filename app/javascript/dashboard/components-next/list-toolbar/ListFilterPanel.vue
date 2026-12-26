<script setup>
import { computed, nextTick, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import ListFilterMenu from './ListFilterMenu.vue';
import {
  SECTION_TITLE_CLASS,
  isNarrowing,
  menuSections,
  nextValue,
  selectedLabels,
} from './filterState';

const props = defineProps({
  // Filters listed when the panel opens.
  filters: { type: Array, required: true },
  // Every filter of the list, with its current value.
  allFilters: { type: Array, required: true },
  label: { type: String, required: true },
  showCount: { type: Boolean, default: false },
});
const emit = defineEmits(['change']);

const LONG_LIST = 6;

const { t } = useI18n();
const open = defineModel('open', { type: Boolean, default: false });
const menu = ref(null);
const drilledKey = ref('');

// Choosing a value can move its filter out of this panel. While the panel is open
// its sections stay where they are.
const openKeys = ref([]);
watch(
  open,
  isOpen => {
    drilledKey.value = '';
    openKeys.value = isOpen ? props.filters.map(({ key }) => key) : [];
  },
  { flush: 'sync' }
);
const shownFilters = computed(() =>
  open.value
    ? props.allFilters.filter(({ key }) => openKeys.value.includes(key))
    : props.filters
);
const drilled = computed(() =>
  shownFilters.value.find(({ key }) => key === drilledKey.value)
);
const count = computed(() => props.filters.filter(isNarrowing).length);

const summaryOf = filter => {
  const labels = selectedLabels(filter);
  if (labels.length > 1) {
    return t('LIST_TOOLBAR.MORE_VALUES', {
      first: labels[0],
      n: labels.length - 1,
    });
  }
  return labels[0] || t('LIST_TOOLBAR.ALL');
};

const sections = computed(() => {
  if (drilled.value) {
    return [
      {
        items: [
          {
            action: 'back',
            role: 'menuitem',
            icon: 'i-lucide-chevron-left',
            label: drilled.value.label,
          },
        ],
      },
      ...menuSections(drilled.value),
    ];
  }
  return shownFilters.value.map(filter =>
    filter.options.length > LONG_LIST
      ? {
          items: [
            {
              action: 'open',
              role: 'menuitem',
              value: filter.key,
              label: filter.label,
              summary: summaryOf(filter),
              opensList: true,
            },
          ],
        }
      : {
          title: filter.label,
          titleClass: SECTION_TITLE_CLASS,
          items: menuSections(filter).flatMap(section => section.items),
        }
  );
});

const drill = async key => {
  drilledKey.value = key;
  await nextTick();
  menu.value?.focusFirst();
};

const onAction = ({ action, value }) => {
  if (action === 'open') drill(value);
  else if (action === 'back') drill('');
  else {
    const filter = shownFilters.value.find(({ key }) => key === action);
    emit('change', filter.key, nextValue(filter, value));
  }
};

const openAt = async key => {
  open.value = true;
  await nextTick();
  const filter = props.filters.find(item => item.key === key);
  if (filter?.options.length > LONG_LIST) drill(key);
  else menu.value?.focusFirst(`[data-testid="filter-option-${key}"]`);
};

const withTestIds = computed(() =>
  sections.value.map(section => ({
    ...section,
    items: section.items.map(item => ({
      ...item,
      testId: `filter-option-${item.action}`,
    })),
  }))
);

defineExpose({ openAt });
</script>

<template>
  <ListFilterMenu
    ref="menu"
    v-model:open="open"
    :menu-sections="withTestIds"
    :show-search="Boolean(drilled)"
    :label="label"
    :close-on-select="false"
    :show-section-dividers="!drilled"
    panel-class="w-[min(16.25rem,calc(100vw-2rem))] [&_[role^=menuitem]]:min-h-8"
    class="shrink-0"
    @action="onAction"
  >
    <template #trigger="{ toggle }">
      <Button
        color="slate"
        size="sm"
        icon="i-lucide-list-filter"
        class="!gap-1.5"
        aria-haspopup="dialog"
        :aria-expanded="open"
        data-testid="list-filters-button"
        @click="toggle"
      >
        <span class="whitespace-nowrap">{{ label }}</span>
        <span
          v-if="showCount && count"
          class="flex h-4 min-w-4 items-center justify-center rounded-full bg-n-brand px-1 text-[0.6875rem] leading-none text-white"
        >
          {{ count }}
        </span>
        <Icon
          v-else-if="!showCount"
          icon="i-lucide-chevron-down"
          class="size-3 shrink-0"
        />
      </Button>
    </template>
  </ListFilterMenu>
</template>
