<script setup>
import { computed, ref, toRef, useSlots, watch } from 'vue';
import { useRoute } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useMediaQuery, useSessionStorage } from '@vueuse/core';
import ListToolbar from 'dashboard/components-next/list-toolbar/ListToolbar.vue';
import ListNoResults from 'dashboard/components-next/list-toolbar/ListNoResults.vue';
import PaginationFooter from 'dashboard/components-next/pagination/PaginationFooter.vue';
import CompactTable from './CompactTable.vue';
import { initialTableState, useListTable } from './useListTable';

const props = defineProps({
  columns: { type: Array, required: true },
  rows: { type: Array, default: () => [] },
  label: { type: String, required: true },
  stateKey: { type: String, default: '' },
  searchPlaceholder: { type: String, default: '' },
  searchable: { type: Boolean, default: true },
  search: { type: Function, default: null },
  serverSide: { type: Boolean, default: false },
  remoteSort: { type: Boolean, default: false },
  total: { type: Number, default: 0 },
  unfilteredTotal: { type: Number, default: null },
  contextFiltered: { type: Boolean, default: false },
  totalLabel: { type: String, default: '' },
  countLabel: { type: Function, default: null },
  selectable: { type: Boolean, default: false },
  perPageOptions: { type: Array, default: () => [15, 25, 50, 100] },
  compact: { type: Boolean, default: false },
  isLoading: { type: Boolean, default: false },
  isUpdating: { type: Boolean, default: false },
});
const emit = defineEmits(['change', 'update:sort', 'clear', 'toggleAll']);
defineOptions({ inheritAttrs: false });
const model = defineModel('state', { type: Object, default: null });
const route = useRoute();
const slots = useSlots();
const { t } = useI18n();
const tableSlots = computed(() =>
  Object.keys(slots).filter(name => !['toolbar', 'body'].includes(name))
);
const isMobile = useMediaQuery('(max-width: 767px)');
const cards = ref(isMobile.value);
const hiddenSort = ref(false);
const sortVisible = ref(false);
const state = model.value
  ? model
  : useSessionStorage(
      `list-table:${route.path}:${props.stateKey}`,
      initialTableState()
    );
const {
  searchQuery,
  toolbarFilters,
  pageRows,
  totalItems,
  setFilter,
  clearFilters,
  sort,
  setPage,
  setPerPage,
} = useListTable({
  rows: toRef(props, 'rows'),
  columns: toRef(props, 'columns'),
  state,
  serverSide: toRef(props, 'serverSide'),
  remoteSort: toRef(props, 'remoteSort'),
  search: toRef(props, 'search'),
  total: toRef(props, 'total'),
});
const mobileSort = computed(() => ({
  key: 'list-table-sort',
  label: t('LIST_TABLE.SORT'),
  icon: 'i-lucide-arrow-up-down',
  persistent: true,
  showChip: !!slots.body || !sortVisible.value,
  value: `${state.value.order}${state.value.sort}`,
  defaultValue: '',
  options: props.columns
    .filter(column => column.sortKey)
    .flatMap(column =>
      ['', '-'].map(order => ({
        value: `${order}${column.sortKey}`,
        label: `${column.label} · ${t(order ? 'LIST_TABLE.DESCENDING' : 'LIST_TABLE.ASCENDING')}`,
      }))
    ),
}));
const filters = computed(() => [
  ...((slots.body || isMobile.value || cards.value || hiddenSort.value) &&
  mobileSort.value.options.length
    ? [mobileSort.value]
    : []),
  ...toolbarFilters.value,
]);
const changeFilter = (key, value) => {
  if (key === 'list-table-sort') {
    sort({
      sort: value.replace(/^-/, ''),
      order: value.startsWith('-') ? '-' : '',
    });
  } else setFilter(key, value);
};
const sortColumn = value => {
  const restore =
    !props.serverSide &&
    !props.remoteSort &&
    state.value.sort === value.sort &&
    state.value.order === '-';
  sort(restore ? { sort: '', order: '' } : value);
};
const showToolbar = computed(
  () =>
    !props.compact ||
    (props.serverSide ? props.total : props.rows.length) >= 25 ||
    state.value.query.length > 0 ||
    toolbarFilters.value.some(filter => filter.value.length)
);
const recordCount = count =>
  props.countLabel
    ? props.countLabel(count)
    : t('LIST_TABLE.COUNT', count, { n: count });
const wholeCountLabel = computed(
  () =>
    props.totalLabel ||
    recordCount(
      props.serverSide
        ? (props.unfilteredTotal ?? props.total)
        : props.rows.length
    )
);
const hasFilters = computed(
  () =>
    props.contextFiltered ||
    Object.values(state.value.filters).some(values => values.length > 0)
);
const clearAll = () => (props.contextFiltered ? emit('clear') : clearFilters());
watch(state, value => emit('change', value), { deep: true, immediate: true });
watch([() => state.value.sort, () => state.value.order], ([sortKey, order]) =>
  emit('update:sort', { sort: sortKey, order })
);
</script>

<template>
  <div
    class="flex min-h-0 min-w-0 flex-1 flex-col gap-4 pb-[calc(5rem+env(safe-area-inset-bottom,0px))] md:pb-0"
    data-list-table
  >
    <ListToolbar
      v-if="showToolbar"
      v-model:search-query="searchQuery"
      :search-placeholder="
        searchable ? searchPlaceholder || t('LIST_TABLE.SEARCH') : ''
      "
      :filters="filters"
      :count="totalItems"
      :total-label="wholeCountLabel"
      :total-count="serverSide ? unfilteredTotal : rows.length"
      :context-filtered="contextFiltered"
      :result-label="
        t('LIST_TABLE.VIEW_RESULTS', { records: recordCount(totalItems) })
      "
      has-footer
      managed-clear
      responsive-filters
      @filter-change="changeFilter"
      @clear="clearAll"
    >
      <template v-if="$slots.toolbar" #filterExtra>
        <slot name="toolbar" :rows="pageRows" />
      </template>
    </ListToolbar>
    <ListNoResults
      v-if="!isLoading && !totalItems && (state.query.trim() || hasFilters)"
      :query="state.query"
      :has-filters="hasFilters"
      @clear="clearAll"
    />
    <!-- Lists that are not a table keep the same search, filters, sorting and paging. -->
    <slot v-else-if="$slots.body" name="body" :rows="pageRows" />
    <CompactTable
      v-else
      v-bind="$attrs"
      :columns="columns"
      :selectable="selectable"
      :rows="pageRows"
      :is-loading="isLoading"
      :is-updating="isUpdating"
      :label="label"
      :active-sort="state.sort"
      :active-ordering="state.order"
      :local-sort="false"
      show-sort-value
      @update:sort="sortColumn"
      @toggle-all="emit('toggleAll', $event, pageRows)"
      @layout-change="cards = $event"
      @hidden-sort-change="hiddenSort = $event"
      @sort-visibility-change="sortVisible = $event"
    >
      <template v-for="name in tableSlots" :key="name" #[name]="slotProps">
        <slot :name="name" v-bind="slotProps || {}" />
      </template>
    </CompactTable>
    <footer
      class="fixed inset-x-0 bottom-0 z-10 bg-n-surface-1 pb-[env(safe-area-inset-bottom,0px)] md:static md:mt-auto md:pb-0"
    >
      <PaginationFooter
        :class="selectable ? 'md:!ps-[3.25rem]' : 'md:!ps-3'"
        :current-page="state.page"
        :items-per-page="state.perPage"
        :total-items="totalItems"
        :total-label="recordCount(totalItems)"
        :per-page-options="
          totalItems > state.perPage || totalItems > Math.min(...perPageOptions)
            ? perPageOptions
            : []
        "
        @update:current-page="setPage"
        @update:items-per-page="setPerPage"
      />
    </footer>
  </div>
</template>
