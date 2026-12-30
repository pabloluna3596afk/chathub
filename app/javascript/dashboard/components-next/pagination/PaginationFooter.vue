<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useNumberFormatter } from 'shared/composables/useNumberFormatter';

import Button from 'dashboard/components-next/button/Button.vue';
import TabBar from 'dashboard/components-next/tabbar/TabBar.vue';

const props = defineProps({
  currentPage: {
    type: Number,
    required: true,
  },
  totalItems: {
    type: Number,
    required: true,
  },
  itemsPerPage: {
    type: Number,
    default: 16,
  },
  perPageOptions: {
    type: Array,
    default: () => [],
  },
  totalLabel: { type: String, default: '' },
  fullCount: { type: Boolean, default: true },
  currentPageInfo: {
    type: String,
    default: '',
  },
  hideEdgeNavigationOnMobile: {
    type: Boolean,
    default: false,
  },
});
const emit = defineEmits(['update:currentPage', 'update:itemsPerPage']);
const { t } = useI18n();
const { formatCompactNumber, formatFullNumber } = useNumberFormatter();

const totalPages = computed(() =>
  Math.ceil(props.totalItems / props.itemsPerPage)
);
const startItem = computed(() =>
  props.totalItems ? (props.currentPage - 1) * props.itemsPerPage + 1 : 0
);
const endItem = computed(() =>
  Math.min(startItem.value + props.itemsPerPage - 1, props.totalItems)
);
const isFirstPage = computed(() => props.currentPage === 1);
const isLastPage = computed(() => props.currentPage >= totalPages.value);
const changePage = newPage => {
  if (newPage >= 1 && newPage <= totalPages.value) {
    emit('update:currentPage', newPage);
  }
};

const showPerPageSelector = computed(() => props.perPageOptions.length > 0);

const currentPageInformation = computed(() => {
  const translationKey =
    props.currentPageInfo ||
    (props.totalLabel
      ? 'PAGINATION_FOOTER.SHOWING_NAMED'
      : 'PAGINATION_FOOTER.SHOWING');
  return t(
    translationKey,
    {
      startItem: formatFullNumber(startItem.value),
      endItem: formatFullNumber(endItem.value),
      totalLabel: props.totalLabel,
      totalItems: props.fullCount
        ? formatFullNumber(props.totalItems)
        : formatCompactNumber(props.totalItems),
    },
    Number(props.totalItems)
  );
});

const pageInfo = computed(() => {
  return t(
    'PAGINATION_FOOTER.CURRENT_PAGE_INFO',
    {
      currentPage: '',
      totalPages: formatCompactNumber(totalPages.value),
    },
    Number(totalPages.value)
  );
});

const perPageTabs = computed(() =>
  props.perPageOptions.map(option => ({
    label: String(option),
    value: Number(option),
  }))
);
const activePerPageIndex = computed(() =>
  perPageTabs.value.findIndex(({ value }) => value === props.itemsPerPage)
);

const selectPerPage = ({ value }) => {
  if (value === props.itemsPerPage) return;
  emit('update:itemsPerPage', value);
};
</script>

<template>
  <div
    class="relative mx-auto flex min-h-[3.375rem] w-full items-center justify-between gap-2 max-sm:gap-1 border-t border-n-weak bg-n-surface-1 py-2 ps-16 pe-[var(--pagination-inline-clearance,1rem)] sm:flex-wrap sm:py-3 sm:ps-6 sm:pe-[var(--pagination-inline-clearance,1.5rem)] before:pointer-events-none before:absolute before:inset-x-0 before:-top-4 before:h-4 before:bg-gradient-to-t before:from-n-surface-1 before:from-0% before:to-transparent"
  >
    <div class="flex min-w-0 items-center gap-3 max-sm:shrink-0">
      <span
        class="whitespace-nowrap text-ctl tabular-nums text-n-slate-11 sm:hidden"
        :aria-label="currentPageInformation"
        >{{ totalLabel || formatFullNumber(totalItems) }}</span
      >
      <span
        class="hidden min-w-0 text-body-main line-clamp-1 text-n-slate-11 sm:inline"
      >
        {{ currentPageInformation }}
      </span>
      <div
        v-if="showPerPageSelector"
        class="hidden sm:inline-flex items-center gap-2 shrink-0"
      >
        <span class="text-sm text-n-slate-11">
          {{ t('PAGINATION_FOOTER.PER_PAGE') }}
        </span>
        <TabBar
          class="tabular-nums [&>button]:min-w-9"
          :tabs="perPageTabs"
          :initial-active-tab="activePerPageIndex"
          :group-label="t('PAGINATION_FOOTER.PER_PAGE')"
          @tab-changed="selectPerPage"
        />
      </div>
    </div>
    <div
      v-if="totalPages > 1"
      class="flex shrink-0 items-center gap-2 max-sm:mx-auto max-sm:max-w-full max-sm:gap-0.5"
    >
      <Button
        v-tooltip="t('PAGINATION_FOOTER.FIRST_PAGE')"
        :aria-label="t('PAGINATION_FOOTER.FIRST_PAGE')"
        icon="i-lucide-chevrons-left"
        variant="ghost"
        size="sm"
        color="slate"
        class="!w-8 !h-6"
        :class="{
          'max-sm:hidden': hideEdgeNavigationOnMobile || totalPages > 1,
        }"
        :disabled="isFirstPage"
        @click="changePage(1)"
      />
      <Button
        v-tooltip="t('PAGINATION_FOOTER.PREVIOUS_PAGE')"
        :aria-label="t('PAGINATION_FOOTER.PREVIOUS_PAGE')"
        icon="i-lucide-chevron-left"
        variant="ghost"
        color="slate"
        size="sm"
        class="!w-8 !h-6"
        :disabled="isFirstPage"
        @click="changePage(currentPage - 1)"
      />
      <div class="inline-flex items-center gap-2 text-sm max-sm:gap-0.5">
        <span
          class="px-3 tabular-nums py-0.5 font-420 bg-n-input-background text-body-main text-n-slate-12 rounded-md max-sm:px-0.5 max-sm:text-ctl"
        >
          {{ formatFullNumber(currentPage) }}
        </span>
        <span class="hidden truncate text-body-main text-n-slate-11 sm:inline">
          {{ pageInfo }}
        </span>
        <span
          class="whitespace-nowrap text-ctl text-n-slate-11 sm:hidden"
          :aria-label="pageInfo"
        >
          {{
            t('PAGINATION_FOOTER.CURRENT_PAGE_INFO_SHORT', {
              totalPages: formatFullNumber(totalPages),
            })
          }}
        </span>
      </div>
      <Button
        v-tooltip="t('PAGINATION_FOOTER.NEXT_PAGE')"
        :aria-label="t('PAGINATION_FOOTER.NEXT_PAGE')"
        icon="i-lucide-chevron-right"
        variant="ghost"
        color="slate"
        size="sm"
        class="!w-8 !h-6"
        :disabled="isLastPage"
        @click="changePage(currentPage + 1)"
      />
      <Button
        v-tooltip="t('PAGINATION_FOOTER.LAST_PAGE')"
        :aria-label="t('PAGINATION_FOOTER.LAST_PAGE')"
        icon="i-lucide-chevrons-right"
        variant="ghost"
        color="slate"
        size="sm"
        class="!w-8 !h-6"
        :class="{
          'max-sm:hidden': hideEdgeNavigationOnMobile || totalPages > 1,
        }"
        :disabled="isLastPage"
        @click="changePage(totalPages)"
      />
    </div>
  </div>
</template>
