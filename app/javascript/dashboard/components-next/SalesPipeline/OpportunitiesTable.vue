<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { formatCurrencyAmount } from 'dashboard/constants/billing';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';
import StageBadge from './StageBadge.vue';

const props = defineProps({
  opportunities: { type: Array, required: true },
  // With the detail panel open only what fits stays; the panel shows the rest.
  narrow: { type: Boolean, default: false },
  selectedId: { type: Number, default: null },
});
const emit = defineEmits(['open']);
const { t } = useI18n();

const NARROW_COLUMNS = ['name', 'stage', 'amount'];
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
    {
      key: 'source',
      label: t('SALES_PIPELINE.SOURCE'),
      class: 'min-w-[7rem]',
      value: row => t(`SALES_PIPELINE.SOURCES.${row.source}`),
    },
  ].filter(({ key }) => !props.narrow || NARROW_COLUMNS.includes(key))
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
          hide-offline-status
        />
      </template>
      <template #cell-stage="{ row }">
        <span class="flex min-w-0"><StageBadge :stage="row.stage" /></span>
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
        <span class="flex min-w-0 items-center gap-2">
          <StageBadge :stage="row.stage" />
          <span class="shrink-0" :class="row.stale ? STALE_CLASS : ''">
            {{ age(row) }}
          </span>
          <span class="min-w-0 truncate">{{ owner(row) }}</span>
        </span>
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
