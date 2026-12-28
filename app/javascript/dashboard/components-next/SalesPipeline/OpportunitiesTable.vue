<script setup>
import { computed, ref, nextTick } from 'vue';
import { useStore } from 'vuex';
import { useI18n } from 'vue-i18n';
import { useElementSize } from '@vueuse/core';
import { formatCurrencyAmount } from 'dashboard/constants/billing';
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
const emit = defineEmits(['open', 'action', 'sort']);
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
  if (row.status !== 'open') return '—';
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
const COMPACT_TABLE_WIDTH = 36 * REM_SIZE;
const WIDER_STAGE_TABLE_WIDTH = 25 * REM_SIZE;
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
const COMPACT_COLUMN_WIDTHS = {
  ...COLUMN_WIDTHS,
  name: 5.25,
  stage: 4.5,
  amount: 4.5,
  movement: 6.5,
  owner: 6.5,
  inbox: 6.5,
  status: 6.5,
  source: 6.5,
};
const { width: tableWidth } = useElementSize(tableRoot);
const compact = computed(
  () => tableWidth.value > 0 && tableWidth.value < COMPACT_TABLE_WIDTH
);
const MOBILE_SORT_COLUMNS = ['source', 'inbox', 'status'];

const amount = row =>
  row.amount == null
    ? t('SALES_PIPELINE.NO_AMOUNT')
    : formatCurrencyAmount(Number(row.amount), row.currency || 'USD');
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
  const widths = compact.value
    ? {
        ...COMPACT_COLUMN_WIDTHS,
        stage: tableWidth.value >= WIDER_STAGE_TABLE_WIDTH ? 6.5 : 4.5,
      }
    : COLUMN_WIDTHS;
  const keys = new Set([...REQUIRED_COLUMNS, tableSort.value.sort]);
  let used = [...keys].reduce((sum, key) => sum + widths[key], 0);
  if (props.canDelete) used += compact.value ? 2 : 3;
  const available = tableWidth.value / REM_SIZE;
  const optional = props.narrow
    ? ['movement']
    : availableColumns.value.map(column => column.key);
  optional.forEach(key => {
    if (!keys.has(key) && used + widths[key] <= available) {
      keys.add(key);
      used += widths[key];
    }
  });
  return availableColumns.value
    .filter(column => keys.has(column.key))
    .map(column => {
      if (!compact.value) {
        if (column.key === 'name') return { ...column, class: 'w-64' };
        if (['stage', 'owner'].includes(column.key)) {
          return { ...column, class: undefined };
        }
        return column;
      }
      if (column.key === 'name') return column;
      if (column.key === 'stage') {
        return {
          ...column,
          class:
            tableWidth.value >= WIDER_STAGE_TABLE_WIDTH
              ? 'w-[6.5rem]'
              : 'w-[4.5rem]',
        };
      }
      return {
        ...column,
        class: column.key === 'amount' ? 'w-[4.5rem]' : 'w-[6.5rem]',
      };
    });
});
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
      class="[&_table]:!w-full [&_table]:table-fixed"
      :class="[
        compact && '[&_th>div]:px-1.5 [&_td]:px-1.5',
        compact &&
          canDelete &&
          '[&_th:last-child]:!w-8 [&_th:last-child]:!min-w-8 [&_th:last-child]:!max-w-8',
      ]"
      fill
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
          :class="compact && '[&_button]:!h-auto [&_button]:min-h-8'"
          @save="saveCell"
          @action="handleCellAction"
        >
          <StageBadge
            :stage="row.stage"
            :class="
              compact &&
              '!whitespace-normal !overflow-visible !text-clip !px-1 break-words'
            "
          />
        </OpportunityCellEditor>
        <StageBadge
          v-else
          :stage="row.stage"
          :class="
            compact &&
            '!whitespace-normal !overflow-visible !text-clip !px-1 break-words'
          "
        />
      </template>
      <template #cell-movement="{ row }">
        <time
          :data-tip="movementLabel(row) !== '—' ? movementDate(row) : undefined"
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
          <span class="flex min-w-0 items-center gap-1.5"
            ><Avatar
              v-if="row.assignee"
              :name="row.assignee.name"
              :src="row.assignee.thumbnail"
              :size="20"
              rounded-full
              hide-offline-status
            /><span class="truncate">{{ owner(row) }}</span></span
          >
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
          <span
            class="tabular-nums"
            :class="row.amount == null ? '' : 'text-n-slate-12'"
          >
            {{ amount(row) }}
          </span>
        </component>
      </template>
      <template #meta="{ row }">
        <div class="flex min-w-0 flex-col gap-1 whitespace-normal">
          <span
            v-if="mobileSortColumn"
            class="min-w-0 break-words text-xs text-n-slate-11"
          >
            {{ mobileSortColumn.label }}:
            {{ mobileSortColumn.value(row) || '—' }}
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
              /><span class="min-w-0 break-words whitespace-normal">{{
                owner(row)
              }}</span>
            </span>
          </span>
        </div>
      </template>
      <template #trailing="{ row }">
        <span
          class="tabular-nums"
          :class="row.amount == null ? '' : 'font-medium text-n-slate-12'"
        >
          {{ amount(row) }}
        </span>
      </template>
    </CompactTable>
  </div>
</template>
