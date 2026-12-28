<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { formatCurrencyAmount } from 'dashboard/constants/billing';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';
import {
  opportunityMovementDays,
  DEFAULT_OPPORTUNITY_SORT,
} from 'dashboard/helper/opportunityOrder';
import { useCalendarTime } from 'dashboard/composables/useCalendarTime';
import StageBadge from './StageBadge.vue';

const props = defineProps({
  sortOrder: { type: String, default: DEFAULT_OPPORTUNITY_SORT },
  showInbox: { type: Boolean, default: false },
  showStatus: { type: Boolean, default: false },
  inboxes: { type: Array, default: () => [] },
  opportunities: { type: Array, required: true },
  // With the detail panel open only what fits stays; the panel shows the rest.
  narrow: { type: Boolean, default: false },
  selectedId: { type: Number, default: null },
});
const emit = defineEmits(['open']);
const { t, locale } = useI18n();
const { formatEventWhen } = useCalendarTime();
const movementLabel = row => {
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
const movementSort = computed(() =>
  ['recent_movement', 'oldest_movement'].includes(props.sortOrder)
);

const NARROW_COLUMNS = ['name', 'stage', 'amount', 'movement'];
const STALE_CLASS = 'text-n-amber-12 dark:text-n-amber-11';

const amount = row =>
  row.amount == null
    ? t('SALES_PIPELINE.NO_AMOUNT')
    : formatCurrencyAmount(Number(row.amount), row.currency || 'USD');
const age = row =>
  row.daysInStage > 0
    ? t('SALES_PIPELINE.PANEL.DAYS', { count: row.daysInStage })
    : t('SALES_PIPELINE.CARD_AGE.TODAY');
const owner = row => row.assignee?.name || t('SALES_PIPELINE.UNASSIGNED');
const staleText = row =>
  row.stale
    ? t('SALES_PIPELINE.STALE', {
        days: row.daysInStage,
        count: row.daysInStage,
      })
    : undefined;

const columns = computed(() =>
  [
    {
      key: 'name',
      label: t('SALES_PIPELINE.CONTACT'),
      class: 'w-[14rem] min-w-[11rem] max-w-[16rem]',
      value: row => row.contact.name,
    },
    {
      key: 'stage',
      label: t('SALES_PIPELINE.STAGE'),
      class: 'min-w-[8rem] max-w-[12rem]',
    },
    {
      key: 'movement',
      label: t('SALES_PIPELINE.NO_MOVEMENT'),
      class: 'min-w-[10rem]',
    },
    {
      key: 'age',
      label: t('SALES_PIPELINE.PANEL.IN_STAGE'),
      class: 'min-w-[7rem]',
    },
    {
      key: 'amount',
      label: t('SALES_PIPELINE.AMOUNT_SHORT'),
      class: 'min-w-[7rem]',
      numeric: true,
    },
    {
      key: 'owner',
      label: t('SALES_PIPELINE.OWNER'),
      class: 'min-w-[8rem] max-w-[12rem]',
      value: owner,
    },
    ...(props.showInbox
      ? [
          {
            key: 'inbox',
            label: t('SALES_PIPELINE.INBOX'),
            value: row =>
              props.inboxes.find(inbox => inbox.id === row.inboxId)?.name,
          },
        ]
      : []),
    ...(props.showStatus
      ? [
          {
            key: 'status',
            label: t('SALES_PIPELINE.STATUS'),
            value: row => t(`SALES_PIPELINE.STATUSES.${row.status}`),
          },
        ]
      : []),
    {
      key: 'source',
      label: t('SALES_PIPELINE.SOURCE'),
      class: 'min-w-[7rem]',
      value: row => t(`SALES_PIPELINE.SOURCES.${row.source}`),
    },
  ].filter(
    ({ key }) =>
      (!props.narrow || NARROW_COLUMNS.includes(key)) &&
      (key !== 'movement' || movementSort.value)
  )
);
</script>

<template>
  <!-- The page is gray: on desktop the table needs its own surface. -->
  <div
    class="flex min-w-0 md:rounded-xl md:border md:border-n-weak md:bg-n-surface-1 md:p-1"
    data-sales-table
  >
    <CompactTable
      fill
      clickable
      :label="t('SALES_PIPELINE.TITLE')"
      :columns="columns"
      :rows="opportunities"
      :row-label="row => row.contact.name"
      :selected-ids="selectedId ? [selectedId] : []"
      @row-click="emit('open', $event.id)"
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
        <span class="flex min-w-0"><StageBadge :stage="row.stage" /></span>
      </template>
      <template #cell-movement="{ row }">
        <span class="flex flex-col py-0.5 leading-4 tabular-nums"
          ><span>{{ movementLabel(row) }}</span
          ><time
            :datetime="
              new Date(
                (row.movementAt ?? row.stageEnteredAt) * 1000
              ).toISOString()
            "
            class="text-xs text-n-slate-11"
            >{{ movementDate(row) }}</time
          ></span
        >
      </template>
      <template #cell-owner="{ row }">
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
      </template>
      <template #cell-age="{ row }">
        <span :class="row.stale ? STALE_CLASS : ''" :data-tip="staleText(row)">
          {{ age(row) }}
          <span v-if="row.stale" class="sr-only">{{ staleText(row) }}</span>
        </span>
      </template>
      <template #cell-amount="{ row }">
        <span
          class="tabular-nums"
          :class="row.amount == null ? '' : 'text-n-slate-12'"
        >
          {{ amount(row) }}
        </span>
      </template>
      <template #meta="{ row }">
        <div class="flex min-w-0 flex-col gap-1">
          <span v-if="movementSort" class="text-xs text-n-slate-11">{{
            $t('SALES_PIPELINE.MOVEMENT_SUMMARY', {
              days: movementLabel(row),
              date: movementDate(row),
            })
          }}</span>
          <span class="flex min-w-0 items-center gap-2">
            <StageBadge :stage="row.stage" />
            <span class="shrink-0" :class="row.stale ? STALE_CLASS : ''">
              {{ age(row) }}
            </span>
            <Avatar
              v-if="row.assignee"
              :name="row.assignee.name"
              :src="row.assignee.thumbnail"
              :size="18"
              rounded-full
              hide-offline-status
            /><span class="min-w-0 truncate">{{ owner(row) }}</span>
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
