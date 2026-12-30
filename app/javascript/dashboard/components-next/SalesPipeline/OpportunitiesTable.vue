<script setup>
import { computed, ref, nextTick } from 'vue';
import { useStore } from 'vuex';
import { useI18n } from 'vue-i18n';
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
import { useSaleAmount } from 'dashboard/composables/useSaleAmount';
import EmptyCell from 'dashboard/components-next/compact-table/EmptyCell.vue';

const props = defineProps({
  sortOrder: { type: String, default: DEFAULT_OPPORTUNITY_SORT },
  showInbox: { type: Boolean, default: false },
  showStatus: { type: Boolean, default: false },
  inboxes: { type: Array, default: () => [] },
  opportunities: { type: Array, required: true },
  selectedId: { type: Number, default: null },
  canDelete: { type: Boolean, default: false },
  canEdit: { type: Boolean, default: false },
  accountId: { type: Number, default: null },
  stages: { type: Array, default: () => [] },
});
const emit = defineEmits([
  'open',
  'action',
  'sort',
  'layoutChange',
  'sortVisibilityChange',
  'hiddenSortChange',
]);
const store = useStore();
const { amountLocale } = useSaleAmount(() => props.accountId);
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

const columns = computed(() =>
  [
    {
      key: 'name',
      label: t('SALES_PIPELINE.CONTACT'),
      value: row => row.contact.name,
      priority: 'essential',
      minWidth: 14,
      name: true,
    },
    {
      key: 'stage',
      label: t('SALES_PIPELINE.STAGE'),
      priority: 'essential',
      minWidth: 9,
      maxWidth: 16,
    },
    {
      key: 'movement',
      label: t('SALES_PIPELINE.NO_MOVEMENT'),
      priority: 'useful',
      minWidth: 8,
      maxWidth: 12,
    },
    {
      key: 'amount',
      label: t('SALES_PIPELINE.AMOUNT_SHORT'),
      priority: 'essential',
      minWidth: 8,
      maxWidth: 16,
      numeric: true,
    },
    {
      key: 'owner',
      label: t('SALES_PIPELINE.OWNER'),
      priority: 'useful',
      minWidth: 10,
      maxWidth: 16,
      name: true,
      subtitle: true,
      value: row => row.assignee?.name,
    },
    ...(props.showInbox || tableSort.value.sort === 'inbox'
      ? [
          {
            key: 'inbox',
            label: t('SALES_PIPELINE.INBOX'),
            priority: 'extra',
            minWidth: 8,
            maxWidth: 16,
            name: true,
            subtitle: true,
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
            priority: 'extra',
            minWidth: 8,
            maxWidth: 12,
            subtitle: true,
            value: row => t(`SALES_PIPELINE.STATUSES.${row.status}`),
          },
        ]
      : []),
    {
      key: 'source',
      label: t('SALES_PIPELINE.SOURCE'),
      priority: 'extra',
      minWidth: 8,
      maxWidth: 12,
      subtitle: true,
      value: row => t(`SALES_PIPELINE.SOURCES.${row.source}`),
    },
  ].map(column => ({ ...column, sortKey: column.key }))
);
</script>

<template>
  <div
    ref="tableRoot"
    tabindex="-1"
    class="flex min-w-0 flex-col"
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
      @layout-change="emit('layoutChange', $event)"
      @sort-visibility-change="emit('sortVisibilityChange', $event)"
      @hidden-sort-change="emit('hiddenSortChange', $event)"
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
          <StageBadge :stage="row.stage" />
        </OpportunityCellEditor>
        <StageBadge v-else :stage="row.stage" />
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
            <span v-if="row.assignee" class="truncate" :data-tip="owner(row)">{{
              owner(row)
            }}</span>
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
            :locale="amountLocale"
            class="text-n-slate-12"
          />
          <EmptyCell
            v-else
            :action="canEdit ? $t('SALES_PIPELINE.ADD_AMOUNT') : ''"
          />
        </component>
      </template>
      <template #card-status="{ row }">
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
          <StageBadge :stage="row.stage" />
        </OpportunityCellEditor>
        <StageBadge v-else :stage="row.stage" />
      </template>
      <template #trailing="{ row }">
        <AccountingAmount
          v-if="row.amount != null"
          :amount="row.amount"
          :currency="row.currency || 'USD'"
          :locale="amountLocale"
          class="font-medium text-n-slate-12"
        />
        <EmptyCell v-else />
      </template>
    </CompactTable>
  </div>
</template>
