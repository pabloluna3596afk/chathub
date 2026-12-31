<script setup>
import { computed, nextTick, reactive, ref, useSlots, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import {
  breakpointsTailwind,
  useBreakpoints,
  useResizeObserver,
  useElementSize,
} from '@vueuse/core';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import CompactTableActions from './CompactTableActions.vue';
import CompactTableSubtitle from './CompactTableSubtitle.vue';
import CompactTableRow from './CompactTableRow.vue';
import { useRowMotion } from './useRowMotion';
import { compareValues } from './compareValues';
import { useTableTooltip } from './useTableTooltip';

/**
 * The one list of the CRM: a compact table on desktop and a card on mobile.
 *
 * Columns may declare priority (essential/useful/extra), minWidth in rem, and
 * subtitle for identifying data to keep below the name when hidden. The first
 * one is the name of the row: it stays in place when scrolling sideways and opens it.
 * `grow` makes a column take the leftover width instead of the name column;
 * `numeric` aligns to the end; `tabular` only gives every digit the same width.
 * `srOnlyLabel` hides the header text visually (keeps it for screen readers).
 * `help` adds an explanation to the header, shown in the table's own tooltip.
 */
const props = defineProps({
  columns: { type: Array, required: true },
  rows: { type: Array, default: () => [] },
  rowKey: { type: String, default: 'id' },
  label: { type: String, required: true },
  rowLabel: { type: Function, default: row => row.name },
  clickable: { type: Boolean, default: false },
  stacked: { type: Boolean, default: false },
  // Scrolls inside its own box; otherwise it grows with the page.
  fill: { type: Boolean, default: false },
  mobileCards: { type: Boolean, default: true },
  selectable: { type: Boolean, default: false },
  revealSelection: { type: Boolean, default: false },
  activeRowId: { type: [Number, String], default: null },
  localSort: { type: Boolean, default: false },
  showSortValue: { type: Boolean, default: false },
  selectedIds: { type: Array, default: () => [] },
  selectAllLabel: { type: String, default: '' },
  selectLabel: { type: Function, default: () => undefined },
  activeSort: { type: String, default: '' },
  activeOrdering: { type: String, default: '' },
  rowActions: { type: Function, default: null },
  rowActionsMenu: { type: Boolean, default: false },
  // A row can open a space of its own below (slot `expanded`); the parent keeps
  // which rows are open and toggles them on `toggleExpand`.
  expandable: { type: Boolean, default: false },
  expandedIds: { type: Array, default: () => [] },
  expandLabel: { type: String, default: '' },
  isLoading: { type: Boolean, default: false },
  isUpdating: { type: Boolean, default: false },
  animateRows: { type: Boolean, default: true },
  loadingRows: { type: Number, default: 8 },
  emptyMessage: { type: String, default: '' },
  groupBy: { type: Function, default: null },
});

const emit = defineEmits([
  'rowClick',
  'toggleRow',
  'toggleAll',
  'update:sort',
  'sortVisibilityChange',
  'layoutChange',
  'hiddenSortChange',
  'toggleExpand',
  'action',
]);

// Each cell draws its own hairline; `border-separate` keeps it on fixed cells
// and lets it follow the rounded ends of every row.
const HEAD_CELL =
  'sticky top-0 h-8 border-0 border-b border-solid border-n-weak bg-n-surface-1 p-0';
// The fill sits inside the cell, so its rounded corners never uncover the rows below.
const HEAD_FILL =
  'flex h-[1.9375rem] items-center bg-n-slate-2 dark:bg-n-solid-2';
const BODY_CELL =
  'h-9 border-0 border-b border-solid border-n-weak px-3 py-0 first:rounded-s-lg last:rounded-e-lg';

const { t, locale } = useI18n();
const localSorting = ref({ sort: '', order: '' });
const sorting = computed(() =>
  props.localSort
    ? localSorting.value
    : { sort: props.activeSort, order: props.activeOrdering }
);
const sortedColumn = computed(() =>
  props.columns.find(column => column.sortKey === sorting.value.sort)
);
const sortedRows = computed(() => {
  if (!props.localSort || !sorting.value.sort) return props.rows;
  const column = sortedColumn.value;
  if (!column) return props.rows;
  const collator = new Intl.Collator(locale.value, {
    sensitivity: 'base',
    numeric: true,
  });
  const valueOf = column.sortValue || column.value || (row => row[column.key]);
  return [...props.rows].sort((a, b) =>
    compareValues(valueOf(a), valueOf(b), collator, sorting.value.order === '-')
  );
});

const slots = useSlots();
const mobileViewport = useBreakpoints(breakpointsTailwind).smaller('md');
const tooltipListeners = useTableTooltip();

// Actions are read once per render, not once per cell.
const sameActions = (left, right) =>
  left?.length === right.length &&
  right.every(
    (action, index) =>
      Object.keys(action).length === Object.keys(left[index]).length &&
      Object.keys(action).every(key => action[key] === left[index][key])
  );
let actionEntries = new Map();
const actionsByRow = computed(previous => {
  const nextEntries = new Map();
  const result = new Map(
    props.rowActions
      ? props.rows.map(row => {
          const key = row[props.rowKey];
          const cached = actionEntries.get(key);
          const entry =
            cached?.row === row
              ? cached
              : { row, actions: computed(() => props.rowActions(row)) };
          nextEntries.set(key, entry);
          const actions = entry.actions.value;
          const existing = previous?.get(key);
          return [key, sameActions(existing, actions) ? existing : actions];
        })
      : []
  );
  actionEntries = nextEntries;
  return result;
});
const moreActionsLabel = computed(() => t('CONVERSATION.HEADER.MORE_ACTIONS'));
const actionsLabel = row => `${moreActionsLabel.value}: ${props.rowLabel(row)}`;
const actionCount = computed(() => {
  const count = Math.max(
    1,
    ...[...actionsByRow.value.values()].map(items =>
      items.length <= 3 ? items.length : 1
    )
  );
  return count;
});
const actionWidth = computed(
  () =>
    ({ 1: 'w-12 min-w-12', 2: 'w-20 min-w-20', 3: 'w-28 min-w-28' })[
      actionCount.value
    ]
);

const primary = computed(() => props.columns[0]);
// Only declared lists opt in; existing consumers keep their viewport layout.
const responsive = computed(() =>
  props.columns.every(column => column.priority && column.minWidth)
);
const scroller = ref(null);
const { width: availableWidth } = useElementSize(scroller);
const rem = ref(16);
const contentLevel = ref(0);
const contentSized = computed(
  () =>
    responsive.value && props.columns.slice(1).every(column => column.maxWidth)
);
const layout = computed(() => {
  if (!responsive.value)
    return { columns: props.columns, cards: mobileViewport.value };
  const actionSpace = contentSized.value ? actionCount.value * 2 + 1 : 5;
  const controls =
    (props.selectable ? 2.5 : 0) +
    (props.expandable ? 3 : 0) +
    (props.rowActions ? actionSpace : 0);
  const fits = columns =>
    (controls + columns.reduce((sum, column) => sum + column.minWidth, 0)) *
      rem.value <=
    availableWidth.value;
  const removable = ['extra', 'useful'].flatMap(priority =>
    contentSized.value
      ? props.columns
          .filter(column => column.priority === priority)
          .reverse()
          .map(column => [column])
      : [props.columns.filter(column => column.priority === priority)]
  );
  let columns = props.columns;
  let removed = 0;
  while (
    removed < removable.length &&
    (!fits(columns) || removed < contentLevel.value)
  ) {
    const columnsToRemove = removable[removed];
    columns = columns.filter(column => !columnsToRemove.includes(column));
    removed += 1;
  }
  return {
    columns,
    cards: !fits(columns) || contentLevel.value > removable.length,
  };
});
const visibleColumns = computed(() => layout.value.columns);
const isMobile = computed(() => props.stacked || layout.value.cards);
const tightCards = computed(() => availableWidth.value < 20 * rem.value);
watch(isMobile, value => emit('layoutChange', value), { immediate: true });
const MIN_WIDTH = {
  8: 'min-w-32',
  9: 'min-w-36',
  10: 'min-w-40',
  12: 'min-w-48',
  14: 'min-w-56',
  20: 'min-w-80',
};
// A column may take the leftover width (`grow`) instead of the name column.
const growing = computed(() => visibleColumns.value.some(c => c.grow));
const columnClass = (column, primaryColumn = false) => {
  if (!contentSized.value) return column.class;
  const absorbs = growing.value ? column.grow : primaryColumn;
  return [MIN_WIDTH[column.minWidth], absorbs ? 'w-full max-w-0' : 'w-px'];
};
watch(
  () =>
    (!isMobile.value || !props.mobileCards) &&
    visibleColumns.value.some(column => column.sortKey === sorting.value.sort),
  visible => emit('sortVisibilityChange', visible),
  { immediate: true }
);
watch(
  () =>
    (isMobile.value && props.mobileCards) ||
    props.columns.some(
      column => column.sortKey && !visibleColumns.value.includes(column)
    ),
  hidden => emit('hiddenSortChange', hidden),
  { immediate: true }
);
const secondary = computed(() => visibleColumns.value.slice(1));
const subtitleColumns = computed(() =>
  props.columns
    .filter(
      column =>
        column.subtitle &&
        (isMobile.value || !visibleColumns.value.includes(column))
    )
    .sort((a, b) => Number(Boolean(b.name)) - Number(Boolean(a.name)))
);
const cardSortColumn = computed(() =>
  (props.localSort || props.showSortValue) &&
  sortedColumn.value &&
  sortedColumn.value.key !== primary.value.key &&
  !subtitleColumns.value.includes(sortedColumn.value)
    ? sortedColumn.value
    : null
);
const showCardSortValue = row =>
  cardSortColumn.value && !cardSortColumn.value.cardValueVisible?.(row);
const isEmpty = computed(() => !props.isLoading && !props.rows.length);
const displayRows = computed(() => {
  if (!props.groupBy)
    return sortedRows.value.map(row => ({ key: row[props.rowKey], row }));
  const groups = new Map();
  sortedRows.value.forEach(row => {
    const key = props.groupBy(row);
    if (!groups.has(key)) groups.set(key, []);
    groups.get(key).push(row);
  });
  return [...groups].flatMap(([group, rows]) => [
    { key: `group-${group}`, group, count: rows.length },
    ...rows.map(row => ({ key: row[props.rowKey], row })),
  ]);
});

const selectedSet = computed(() => new Set(props.selectedIds));
const isSelected = row => selectedSet.value.has(row[props.rowKey]);
const selectedInPage = computed(() => props.rows.filter(isSelected).length);
const allSelected = computed(
  () => props.rows.length > 0 && selectedInPage.value === props.rows.length
);

const cellValue = (row, column) => {
  const value = column.value ? column.value(row) : row[column.key];
  return value === undefined || value === null || value === '' ? null : value;
};

const isSorted = column =>
  Boolean(column.sortKey) && column.sortKey === sorting.value.sort;
const ariaSort = column => {
  if (!column.sortKey) return undefined;
  if (!isSorted(column)) return 'none';
  return sorting.value.order === '-' ? 'descending' : 'ascending';
};
const sortBy = column => {
  if (props.localSort) {
    localSorting.value =
      isSorted(column) && sorting.value.order === '-'
        ? { sort: '', order: '' }
        : {
            sort: column.sortKey,
            order: isSorted(column) ? '-' : '',
          };
    return;
  }
  const order = isSorted(column) && sorting.value.order !== '-' ? '-' : '';
  emit('update:sort', { sort: column.sortKey, order });
};

const openRow = row => {
  if (props.clickable) emit('rowClick', row);
};

// Only a table wider than its box marks what is hidden on each side.
const table = ref(null);
useRowMotion(
  scroller,
  computed(() => displayRows.value.map(item => item.key)),
  computed(() => props.animateRows && !props.isLoading)
);
let fitting = 0;
const fitContent = async (reset = false) => {
  if (!contentSized.value) return;
  fitting += 1;
  const run = fitting;
  if (reset) contentLevel.value = 0;
  await nextTick();
  while (
    run === fitting &&
    table.value &&
    contentLevel.value <=
      props.columns.filter(column => column.priority !== 'essential').length &&
    table.value.scrollWidth > availableWidth.value + 1
  ) {
    contentLevel.value += 1;
    // Let the browser size the remaining columns before checking the table again.
    // eslint-disable-next-line no-await-in-loop
    await nextTick();
  }
};
watch([availableWidth, rem, () => props.columns], () => fitContent(true), {
  flush: 'post',
  immediate: true,
});
watch(
  () => props.rows,
  (rows, previous) => {
    const previousRows = new Set(previous);
    const reordered =
      rows.length === previous.length &&
      rows.every(row => previousRows.has(row));
    fitContent(!reordered);
  },
  { flush: 'post' }
);
const hidden = reactive({ start: false, end: false });
const updateHidden = () => {
  const element = scroller.value;
  if (!element || !props.fill) return;
  const scrolled = Math.abs(element.scrollLeft);
  hidden.start = scrolled > 1;
  hidden.end = scrolled + element.clientWidth < element.scrollWidth - 1;
};
useResizeObserver([scroller, table], () => {
  rem.value = parseFloat(getComputedStyle(document.documentElement).fontSize);
  updateHidden();
  fitContent();
});

// A page that scrolls keeps its top padding above the fixed header: cover it.
const headCover = computed(() =>
  props.fill
    ? ''
    : "before:absolute before:inset-x-0 before:-top-4 before:h-4 before:bg-n-surface-1 before:content-['']"
);

const nameShadow = computed(() =>
  hidden.start
    ? 'shadow-[6px_0_8px_-6px_rgba(0,0,0,0.16)] dark:shadow-[6px_0_8px_-6px_rgba(0,0,0,0.6)]'
    : ''
);
const actionsShadow = computed(() =>
  hidden.end
    ? 'shadow-[-6px_0_8px_-6px_rgba(0,0,0,0.16)] dark:shadow-[-6px_0_8px_-6px_rgba(0,0,0,0.6)]'
    : ''
);
const nameOffset = computed(() => (props.selectable ? 'start-10' : 'start-0'));

// Fixed cells need a solid color, or the content under them shows through.
const rowBackground = row =>
  isSelected(row) || row[props.rowKey] === props.activeRowId
    ? 'bg-n-slate-3 dark:bg-n-solid-3'
    : 'bg-n-surface-1 group-hover:bg-n-slate-2 dark:group-hover:bg-n-solid-2';
</script>

<template>
  <div
    ref="scroller"
    v-overlay-scrollbar
    :class="[
      fill ? 'relative z-0 min-h-0 w-full flex-1 overflow-auto' : '',
      { 'w-full min-w-0': responsive },
    ]"
    data-compact-table
    v-on="tooltipListeners"
    @scroll.passive="updateHidden"
  >
    <div
      v-if="isMobile && localSort && !isEmpty"
      class="mb-2 flex flex-wrap gap-x-3"
      role="group"
      :aria-label="label"
    >
      <button
        v-for="column in columns.filter(item => item.sortKey)"
        :key="column.key"
        type="button"
        class="inline-flex min-h-11 items-center gap-1 rounded-md text-ctl text-n-slate-11 focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand"
        :aria-pressed="isSorted(column)"
        @click="sortBy(column)"
      >
        {{ column.label }}
        <span
          aria-hidden="true"
          class="size-3 shrink-0"
          :class="
            isSorted(column)
              ? [
                  sorting.order === '-'
                    ? 'i-lucide-arrow-down'
                    : 'i-lucide-arrow-up',
                  'text-n-brand',
                ]
              : 'i-lucide-arrow-up-down'
          "
        />
      </button>
    </div>
    <span class="sr-only" role="status">
      {{ isLoading || isUpdating ? t('GENERAL.TABLE.LOADING') : '' }}
    </span>

    <div
      v-if="isEmpty"
      class="flex min-h-40 flex-col items-center justify-center gap-3 px-4 text-center text-sm text-n-slate-11"
    >
      <slot name="empty">{{ emptyMessage }}</slot>
    </div>

    <!-- Mobile: one card per row -->
    <ul
      v-else-if="isMobile && mobileCards"
      class="m-0 flex list-none flex-col gap-2 p-0 transition-opacity"
      :class="{ 'opacity-60': isUpdating }"
      :aria-label="label"
      :aria-busy="isLoading || isUpdating"
    >
      <template v-if="isLoading">
        <li
          v-for="index in loadingRows"
          :key="index"
          class="flex h-14 items-center gap-3 rounded-xl bg-n-solid-2 px-3 outline outline-1 -outline-offset-1 outline-n-container"
          aria-hidden="true"
        >
          <span class="size-8 animate-pulse rounded-lg bg-n-alpha-2" />
          <span class="h-3 w-2/5 animate-pulse rounded bg-n-alpha-2" />
        </li>
      </template>
      <template v-else>
        <template v-for="{ row, group, count, key } in displayRows" :key="key">
          <li
            v-if="group"
            class="px-3 pb-1 pt-4 text-ctl font-medium text-n-slate-12"
          >
            <slot name="group" :group="group" :count="count">
              {{ group }} {{ count }}
            </slot>
          </li>
          <li
            v-else
            class="group/row flex min-h-14 min-w-0 items-center gap-3 rounded-xl bg-n-solid-2 px-3 py-2 outline outline-1 -outline-offset-1 outline-n-container dark:bg-n-solid-3"
            :class="{ 'cursor-pointer': clickable, 'flex-wrap': tightCards }"
            data-compact-card
            :data-row-key="row[rowKey]"
            :tabindex="clickable ? 0 : undefined"
            @click="openRow(row)"
            @keydown.enter.self="openRow(row)"
          >
            <div
              v-if="selectable"
              class="shrink-0"
              :class="
                slots['leading-action']
                  ? 'flex w-9 items-center justify-center'
                  : ''
              "
              @click.stop
            >
              <Checkbox
                :model-value="isSelected(row)"
                :aria-label="selectLabel(row)"
                @change="
                  emit('toggleRow', {
                    id: row[rowKey],
                    value: $event.target.checked,
                  })
                "
              />
            </div>
            <div
              v-if="slots['leading-action']"
              class="flex shrink-0"
              @click.stop
            >
              <slot name="leading-action" :row="row" />
            </div>
            <div v-if="slots.leading && !tightCards" class="flex shrink-0">
              <slot name="leading" :row="row" :size="32" />
            </div>
            <div class="flex min-w-0 flex-1 flex-col gap-0.5">
              <component
                :is="clickable ? 'button' : 'span'"
                :type="clickable ? 'button' : undefined"
                class="min-w-0 truncate p-0 text-start text-sm font-medium text-n-slate-12"
              >
                <slot name="title" :row="row">
                  {{ cellValue(row, primary) }}
                </slot>
              </component>
              <div
                v-if="showCardSortValue(row)"
                class="min-w-0 truncate text-ctl text-n-slate-11"
              >
                <slot
                  :name="`cell-${cardSortColumn.key}`"
                  :row="row"
                  :column="cardSortColumn"
                >
                  {{ cellValue(row, cardSortColumn) }}
                </slot>
              </div>
              <CompactTableSubtitle
                v-if="responsive"
                :columns="subtitleColumns"
                :row="row"
              />
              <div
                v-else-if="slots.meta && !showCardSortValue(row)"
                class="min-w-0 truncate text-ctl text-n-slate-11"
              >
                <slot name="meta" :row="row" />
              </div>
              <div
                v-if="slots['card-status']"
                class="min-w-0 text-ctl text-n-slate-11"
                @click.stop
              >
                <slot name="card-status" :row="row" />
              </div>
            </div>
            <div
              v-if="slots.trailing"
              class="flex shrink-0 items-center text-ctl text-n-slate-11"
              :class="{ 'order-last w-full': tightCards }"
            >
              <slot name="trailing" :row="row" />
            </div>
            <div
              v-if="actionsByRow.get(row[rowKey])?.length"
              class="shrink-0"
              @click.stop
            >
              <CompactTableActions
                :force-menu="rowActionsMenu"
                mobile
                :items="actionsByRow.get(row[rowKey])"
                :label="actionsLabel(row)"
                @action="emit('action', { row, action: $event.action })"
              />
            </div>
          </li>
        </template>
      </template>
    </ul>

    <table
      v-else
      ref="table"
      class="border-separate border-spacing-0 text-ctl"
      :class="
        contentSized
          ? 'w-full table-auto'
          : fill
            ? 'w-max min-w-full'
            : 'w-full table-fixed'
      "
      :aria-label="label"
      :aria-busy="isLoading || isUpdating"
    >
      <thead>
        <tr>
          <th
            v-if="selectable"
            scope="col"
            class="start-0 z-[3] w-10 min-w-10 max-w-10"
            :class="[HEAD_CELL, headCover]"
          >
            <div class="rounded-ss-lg px-3" :class="HEAD_FILL">
              <Checkbox
                :class="
                  revealSelection && !selectedInPage
                    ? 'opacity-0 focus-within:opacity-100 hover:opacity-100 [@media(hover:none)]:opacity-100'
                    : ''
                "
                :model-value="allSelected"
                :indeterminate="selectedInPage > 0 && !allSelected"
                :disabled="isLoading"
                :aria-label="selectAllLabel"
                @change="emit('toggleAll', $event.target.checked)"
              />
            </div>
          </th>
          <th
            v-for="(column, index) in visibleColumns"
            :key="column.key"
            scope="col"
            class="text-xs font-medium text-n-slate-11"
            :class="[
              HEAD_CELL,
              columnClass(column, index === 0),
              headCover,
              index ? 'z-[2]' : ['z-[3]', nameOffset, nameShadow],
            ]"
            :aria-sort="ariaSort(column)"
          >
            <div
              class="px-3"
              :class="[
                HEAD_FILL,
                column.numeric ? 'justify-end' : 'justify-start',
                !index && !selectable && 'rounded-ss-lg',
                index === visibleColumns.length - 1 &&
                  !rowActions &&
                  !expandable &&
                  'rounded-se-lg',
              ]"
            >
              <button
                v-if="column.sortKey"
                type="button"
                class="group/sort -mx-1.5 inline-flex h-6 min-w-0 items-center gap-1 rounded-md px-1.5 text-xs font-medium hover:text-n-slate-12"
                :class="[
                  { 'text-n-slate-12': isSorted(column) },
                  column.numeric ? 'flex-row-reverse' : '',
                ]"
                @click="sortBy(column)"
              >
                <span
                  :class="[
                    responsive ? 'whitespace-nowrap' : 'truncate',
                    column.help
                      ? 'border-0 border-b border-dotted border-n-slate-8'
                      : '',
                  ]"
                  :data-tip="column.help || undefined"
                >
                  {{ column.label }}
                </span>
                <span
                  aria-hidden="true"
                  class="size-3 shrink-0"
                  :class="
                    isSorted(column)
                      ? [
                          'text-n-brand',
                          sorting.order === '-'
                            ? 'i-lucide-arrow-down'
                            : 'i-lucide-arrow-up',
                        ]
                      : 'i-lucide-arrow-up-down opacity-0 group-hover/sort:opacity-100 group-focus-visible/sort:opacity-100'
                  "
                />
              </button>
              <div
                v-else
                :class="[
                  column.srOnlyLabel
                    ? 'sr-only'
                    : responsive
                      ? 'whitespace-nowrap'
                      : 'truncate',
                  column.help
                    ? 'border-0 border-b border-dotted border-n-slate-8'
                    : '',
                ]"
                :data-tip="column.help || undefined"
              >
                {{ column.label }}
              </div>
            </div>
          </th>
          <th
            v-if="expandable"
            scope="col"
            class="z-[2] w-10 min-w-10 max-w-10"
            :class="[HEAD_CELL, headCover]"
          >
            <div :class="[HEAD_FILL, !rowActions && 'rounded-se-lg']">
              <span class="sr-only">{{ expandLabel }}</span>
            </div>
          </th>
          <th
            v-if="rowActions"
            scope="col"
            class="end-0 z-[3]"
            :class="[HEAD_CELL, headCover, actionsShadow, actionWidth]"
          >
            <div class="rounded-se-lg" :class="HEAD_FILL">
              <span class="sr-only">{{ t('GENERAL.TABLE.ACTIONS') }}</span>
            </div>
          </th>
        </tr>
      </thead>

      <tbody v-if="isLoading" aria-hidden="true">
        <tr
          v-for="index in loadingRows"
          :key="index"
          class="group"
          data-loading-row
        >
          <td v-if="selectable" :class="BODY_CELL">
            <span class="block size-4 animate-pulse rounded bg-n-alpha-2" />
          </td>
          <td
            v-for="(column, position) in visibleColumns"
            :key="column.key"
            :class="[BODY_CELL, column.class]"
          >
            <span
              class="flex items-center gap-2"
              :class="{ 'justify-end': column.numeric }"
            >
              <span
                v-if="!position && slots.leading"
                class="size-6 shrink-0 animate-pulse rounded-md bg-n-alpha-2"
              />
              <span
                class="h-3 animate-pulse rounded bg-n-alpha-2"
                :class="(index + position) % 2 ? 'w-1/2' : 'w-2/3'"
              />
            </span>
          </td>
          <td v-if="expandable" :class="BODY_CELL" />
          <td v-if="rowActions" :class="BODY_CELL" />
        </tr>
      </tbody>

      <tbody
        v-else
        class="transition-opacity"
        :class="{ 'opacity-60': isUpdating }"
      >
        <CompactTableRow
          v-for="{ row, group, count, key } in displayRows"
          :key="key"
          :row="row"
          :group="group"
          :count="count"
          :row-key="rowKey"
          :cell-slots="slots"
          :slot-names="Object.keys(slots).join(',')"
          :primary="primary"
          :responsive="responsive"
          :content-sized="contentSized"
          :column-class="columnClass"
          :subtitle-columns="subtitleColumns"
          :secondary="secondary"
          :clickable="clickable"
          :selectable="selectable"
          :reveal-selection="revealSelection"
          :selected="row ? isSelected(row) : false"
          :select-label="row ? selectLabel(row) : undefined"
          :body-cell="BODY_CELL"
          :background="row ? rowBackground(row) : ''"
          :name-offset="nameOffset"
          :name-shadow="nameShadow"
          :actions-shadow="actionsShadow"
          :expandable="expandable"
          :expanded="row ? expandedIds.includes(row[rowKey]) : false"
          :expand-label="expandLabel"
          :has-actions="Boolean(rowActions)"
          :force-actions-menu="rowActionsMenu"
          :actions="row ? actionsByRow.get(row[rowKey]) : undefined"
          :actions-label="row ? actionsLabel(row) : ''"
          :cell-value="cellValue"
          @row-click="openRow"
          @toggle-row="emit('toggleRow', $event)"
          @toggle-expand="emit('toggleExpand', $event)"
          @action="emit('action', $event)"
        />
      </tbody>
    </table>
  </div>
</template>
