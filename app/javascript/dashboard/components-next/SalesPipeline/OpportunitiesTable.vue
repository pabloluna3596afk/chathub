<script setup>
import { computed, ref, nextTick, watch } from 'vue';
import { useStore } from 'vuex';
import { useI18n } from 'vue-i18n';
import { useElementSize } from '@vueuse/core';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';
import {
  opportunityMovementDays,
  DEFAULT_OPPORTUNITY_SORT,
  opportunityTableSort,
} from 'dashboard/helper/opportunityOrder';
import { useCalendarTime } from 'dashboard/composables/useCalendarTime';
import StageBadge from './StageBadge.vue';
import OpportunityCellEditor from './OpportunityCellEditor.vue';
import { salesErrorText } from 'dashboard/helper/salesError';
import AccountingAmount from 'dashboard/components-next/compact-table/AccountingAmount.vue';
import EmptyCell from 'dashboard/components-next/compact-table/EmptyCell.vue';

const props = defineProps({
  sortOrder: { type: String, default: DEFAULT_OPPORTUNITY_SORT },
  showInbox: { type: Boolean, default: false },
  showStatus: { type: Boolean, default: false },
  inboxes: { type: Array, default: () => [] },
  opportunities: { type: Array, required: true },
  // With the detail panel open only what fits stays; the panel shows the rest.
  narrow: { type: Boolean, default: false },
  selectedId: { type: Number, default: null },
  canDelete: { type: Boolean, default: false },
  canEdit: { type: Boolean, default: false },
  accountId: { type: Number, default: null },
  stages: { type: Array, default: () => [] },
});
const emit = defineEmits(['open', 'action', 'sort', 'layoutChange']);
const store = useStore();
const tableRoot = ref(null);
const editError = ref('');
const saving = ref(false);
const busy = computed(
  () => saving.value || store.getters['opportunities/getUIFlags'].isMutating
);
const tableSort = computed(() => opportunityTableSort(props.sortOrder));
const { t, locale } = useI18n();
const { formatEventWhen } = useCalendarTime();
const movementLabel = row => {
  if (row.status !== 'open') return '';
  const count = opportunityMovementDays(row);
  return count
    ? t('SALES_PIPELINE.MOVEMENT_DAYS', count, { count })
    : t('SALES_PIPELINE.CARD_AGE.TODAY');
};
const movementDate = row =>
  formatEventWhen(
    new Date((row.movementAt ?? row.stageEnteredAt) * 1000).toISOString(),
    locale.value
  );
const REQUIRED_COLUMNS = ['name', 'stage', 'amount'];
const REM_SIZE = 16;
const MIN_CONTACT_WIDTH = 9;
const CONTACT_WIDTH_CLASSES = {
  9: 'w-36 min-w-36',
  10: 'w-40 min-w-40',
  11: 'w-44 min-w-44',
  12: 'w-48 min-w-48',
  13: 'w-52 min-w-52',
  14: 'w-56 min-w-56',
  15: 'w-60 min-w-60',
  16: 'w-64 min-w-64',
};
const COLUMN_WIDTHS = {
  name: 16,
  stage: 9,
  movement: 9,
  amount: 7,
  owner: 10,
  inbox: 8,
  status: 8,
  source: 6,
};
const COLUMN_CLASSES = {
  stage: 'min-w-36',
  movement: 'w-36 min-w-36',
  amount: 'w-28 min-w-28',
  owner: 'min-w-40',
  inbox: 'w-32 min-w-32',
  status: 'w-32 min-w-32',
  source: 'w-24 min-w-24',
};
const { width: tableWidth } = useElementSize(tableRoot);
const MOBILE_SORT_COLUMNS = ['source', 'inbox', 'status'];

const owner = row => row.assignee?.name || t('SALES_PIPELINE.UNASSIGNED');
const focusCell = (id, field, rowIndex) => {
  const nextRow =
    props.opportunities.find(row => row.id === id) ||
    props.opportunities[Math.min(rowIndex, props.opportunities.length - 1)];
  const nextCell =
    nextRow &&
    tableRoot.value?.querySelector(
      `[data-opportunity-cell="${nextRow.id}-${field}"]`
    );
  const target =
    nextCell ||
    tableRoot.value ||
    document.querySelector('[data-sales-toolbar] input');
  target?.focus({ preventScroll: true });
};
const handleCellAction = event => {
  const index = props.opportunities.findIndex(
    row => row.id === event.opportunity.id
  );
  emit('action', {
    ...event,
    afterClose: () => focusCell(event.opportunity.id, 'stage', index),
  });
};
const saveCell = async ({ opportunity, action, payload, patch }) => {
  editError.value = '';
  saving.value = true;
  const rowIndex = props.opportunities.findIndex(
    row => row.id === opportunity.id
  );
  const scroll = tableRoot.value.querySelector('[data-compact-table]');
  const { scrollLeft, scrollTop } = scroll;
  try {
    await store.dispatch(
      action ? 'opportunities/transition' : 'opportunities/update',
      {
        accountId: props.accountId,
        id: opportunity.id,
        action,
        payload,
        optimistic: action ? true : patch || payload,
      }
    );
  } catch (error) {
    editError.value = salesErrorText(error, t);
  } finally {
    saving.value = false;
    await nextTick();
    scroll.scrollTo({ left: scrollLeft, top: scrollTop, behavior: 'instant' });
    const focusedRowLeft =
      !props.opportunities.some(row => row.id === opportunity.id) &&
      tableRoot.value?.contains(document.activeElement);
    if (document.activeElement === document.body || focusedRowLeft) {
      let field = 'owner';
      if (action) field = 'stage';
      else if (Object.hasOwn(payload, 'amount')) field = 'amount';
      focusCell(opportunity.id, field, rowIndex);
    }
  }
};

const availableColumns = computed(() =>
  [
    {
      key: 'name',
      label: t('SALES_PIPELINE.CONTACT'),
      value: row => row.contact.name,
    },
    {
      key: 'stage',
      label: t('SALES_PIPELINE.STAGE'),
      class: 'w-32',
    },
    {
      key: 'movement',
      label: t('SALES_PIPELINE.NO_MOVEMENT'),
      class: 'w-36',
    },
    {
      key: 'amount',
      label: t('SALES_PIPELINE.AMOUNT_SHORT'),
      class: 'w-28',
      numeric: true,
    },
    {
      key: 'owner',
      label: t('SALES_PIPELINE.OWNER'),
      class: 'w-32',
      value: owner,
    },
    ...(props.showInbox || tableSort.value.sort === 'inbox'
      ? [
          {
            key: 'inbox',
            label: t('SALES_PIPELINE.INBOX'),
            class: 'w-32',
            value: row =>
              props.inboxes.find(inbox => inbox.id === row.inboxId)?.name,
          },
        ]
      : []),
    ...(props.showStatus || tableSort.value.sort === 'status'
      ? [
          {
            key: 'status',
            label: t('SALES_PIPELINE.STATUS'),
            class: 'w-32',
            value: row => t(`SALES_PIPELINE.STATUSES.${row.status}`),
          },
        ]
      : []),
    {
      key: 'source',
      label: t('SALES_PIPELINE.SOURCE'),
      class: 'w-24',
      value: row => t(`SALES_PIPELINE.SOURCES.${row.source}`),
    },
  ].map(column => ({ ...column, sortKey: column.key }))
);
const columns = computed(() => {
  const keys = new Set([...REQUIRED_COLUMNS, tableSort.value.sort]);
  let used = [...keys].reduce((sum, key) => sum + COLUMN_WIDTHS[key], 0);
  if (props.canDelete) used += 3;
  const available = tableWidth.value / REM_SIZE;
  const optional = props.narrow
    ? ['movement']
    : availableColumns.value.map(column => column.key);
  optional.forEach(key => {
    if (!keys.has(key) && used + COLUMN_WIDTHS[key] <= available) {
      keys.add(key);
      used += COLUMN_WIDTHS[key];
    }
  });
  const contactWidth = Math.max(
    MIN_CONTACT_WIDTH,
    Math.floor(COLUMN_WIDTHS.name - Math.max(0, used - available))
  );
  return availableColumns.value
    .filter(column => keys.has(column.key))
    .map(column => ({
      ...column,
      class:
        column.key === 'name'
          ? CONTACT_WIDTH_CLASSES[contactWidth]
          : COLUMN_CLASSES[column.key],
    }));
});
const stacked = computed(() => {
  const minimumWidth = columns.value.reduce(
    (sum, column) =>
      sum +
      (column.key === 'name' ? MIN_CONTACT_WIDTH : COLUMN_WIDTHS[column.key]),
    props.canDelete ? 3 : 0
  );
  return tableWidth.value > 0 && tableWidth.value < minimumWidth * REM_SIZE;
});
watch(stacked, value => emit('layoutChange', value), { immediate: true });
const mobileSortColumn = computed(() =>
  MOBILE_SORT_COLUMNS.includes(tableSort.value.sort)
    ? columns.value.find(column => column.key === tableSort.value.sort)
    : null
);
</script>

<template>
  <div
    ref="tableRoot"
    tabindex="-1"
    class="flex min-w-0 flex-col md:rounded-xl md:border md:border-n-weak md:bg-n-surface-1 md:p-1"
    data-sales-table
  >
    <p
      v-if="editError"
      role="alert"
      class="m-0 px-3 py-2 text-ctl text-n-ruby-11"
    >
      {{ editError }}
    </p>
    <CompactTable
      class="[&_table]:!w-full [&_table]:table-auto [&_.truncate]:!whitespace-normal [&_.truncate]:!overflow-visible [&_.truncate]:!text-clip [&_.truncate]:break-words [&_td_button]:!h-auto [&_td_button]:min-h-8"
      fill
      :stacked="stacked"
      clickable
      animate-rows
      :label="t('SALES_PIPELINE.TITLE')"
      :columns="columns"
      :rows="opportunities"
      :active-sort="tableSort.sort"
      :active-ordering="tableSort.order"
      :row-label="row => row.contact.name"
      :selected-ids="selectedId ? [selectedId] : []"
      :row-actions="
        canDelete
          ? () => [
              {
                action: 'delete',
                label: t('SALES_PIPELINE.DELETE'),
                icon: 'i-lucide-trash-2',
              },
            ]
          : undefined
      "
      @update:sort="emit('sort', $event)"
      @row-click="emit('open', $event.id)"
      @action="
        emit('action', { opportunity: $event.row, action: $event.action })
      "
    >
      <template #leading="{ row, size }">
        <Avatar
          :name="row.contact.name"
          :src="row.contact.thumbnail"
          :size="size"
          rounded-full
          hide-offline-status
        />
      </template>
      <template #cell-stage="{ row }">
        <OpportunityCellEditor
          v-if="canEdit"
          :row="row"
          field="stage"
          :label="`${t('SALES_PIPELINE.STAGE')}: ${row.contact.name}`"
          :stages="stages"
          :disabled="busy"
          @save="saveCell"
          @action="handleCellAction"
        >
          <StageBadge
            :stage="row.stage"
            class="!whitespace-normal !overflow-visible !text-clip break-words"
          />
        </OpportunityCellEditor>
        <StageBadge
          v-else
          :stage="row.stage"
          class="!whitespace-normal !overflow-visible !text-clip break-words"
        />
      </template>
      <template #cell-movement="{ row }">
        <time
          :data-tip="movementLabel(row) ? movementDate(row) : undefined"
          :datetime="
            new Date(
              (row.movementAt ?? row.stageEnteredAt) * 1000
            ).toISOString()
          "
          class="tabular-nums"
          >{{ movementLabel(row) }}</time
        >
      </template>
      <template #cell-owner="{ row }">
        <component
          :is="canEdit ? OpportunityCellEditor : 'div'"
          v-bind="
            canEdit
              ? {
                  row,
                  field: 'owner',
                  label: `${t('SALES_PIPELINE.OWNER')}: ${row.contact.name}`,
                  disabled: busy,
                }
              : {}
          "
          @save="saveCell"
        >
          <span class="flex min-w-0 items-center gap-1.5">
            <Avatar
              v-if="row.assignee"
              :name="row.assignee.name"
              :src="row.assignee.thumbnail"
              :size="20"
              rounded-full
              hide-offline-status
            />
            <span v-if="row.assignee" class="truncate">{{ owner(row) }}</span>
            <EmptyCell
              v-else
              :action="canEdit ? $t('SALES_PIPELINE.ASSIGN') : ''"
            />
          </span>
        </component>
      </template>
      <template #cell-amount="{ row }">
        <component
          :is="canEdit ? OpportunityCellEditor : 'div'"
          v-bind="
            canEdit
              ? {
                  row,
                  field: 'amount',
                  label: `${t('SALES_PIPELINE.AMOUNT_SHORT')}: ${row.contact.name}`,
                  disabled: busy,
                }
              : {}
          "
          @save="saveCell"
        >
          <AccountingAmount
            v-if="row.amount != null"
            :amount="row.amount"
            :currency="row.currency || 'USD'"
            class="text-n-slate-12"
          />
          <EmptyCell
            v-else
            :action="canEdit ? $t('SALES_PIPELINE.ADD_AMOUNT') : ''"
          />
        </component>
      </template>
      <template #meta="{ row }">
        <div class="flex min-w-0 flex-col gap-1 whitespace-normal">
          <span
            v-if="mobileSortColumn"
            class="min-w-0 break-words text-xs text-n-slate-11"
          >
            {{ mobileSortColumn.label }}:
            {{ mobileSortColumn.value(row) }}
          </span>
          <span class="text-xs text-n-slate-11"
            >{{ $t('SALES_PIPELINE.NO_MOVEMENT') }}:
            {{ movementLabel(row) }}</span
          >
          <span class="flex min-w-0 flex-wrap items-center gap-x-2 gap-y-1">
            <StageBadge
              :stage="row.stage"
              class="!whitespace-normal !overflow-visible !text-clip break-words"
            />
            <span class="inline-flex min-w-0 items-center gap-1.5">
              <Avatar
                v-if="row.assignee"
                :name="row.assignee.name"
                :src="row.assignee.thumbnail"
                :size="18"
                rounded-full
                hide-offline-status
              /><span
                v-if="row.assignee"
                class="min-w-0 break-words whitespace-normal"
                >{{ owner(row) }}</span
              >
              <EmptyCell v-else />
            </span>
          </span>
        </div>
      </template>
      <template #trailing="{ row }">
        <AccountingAmount
          v-if="row.amount != null"
          :amount="row.amount"
          :currency="row.currency || 'USD'"
          class="font-medium text-n-slate-12"
        />
        <EmptyCell v-else />
      </template>
    </CompactTable>
  </div>
</template>
