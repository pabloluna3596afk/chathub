<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import {
  COMPACT_TABLE_CELL,
  COMPACT_TABLE_HEAD,
  COMPACT_TABLE_ROW,
  COMPACT_TABLE_SHELL,
  compactCellBackground,
} from 'dashboard/helper/compactTable';
import { CHAT_ACTION_TOOLTIP_CLASS } from 'dashboard/helper/chatActionTooltip';
import { CRM_RAISED_SURFACE } from 'dashboard/helper/crmSurface';
import { formatCurrencyAmount } from 'dashboard/constants/billing';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import StageBadge from './StageBadge.vue';

const props = defineProps({
  opportunities: { type: Array, required: true },
  // With the detail panel open only what fits stays; the panel shows the rest.
  narrow: { type: Boolean, default: false },
  selectedId: { type: Number, default: null },
});
const emit = defineEmits(['open']);
const { t } = useI18n();
// Rows need a visible line in dark, where the weak one matches the background.
const LINE = 'dark:border-n-strong';
const COLUMNS = [
  { key: 'name', label: 'CONTACT', width: 'w-[14rem]' },
  { key: 'stage', label: 'STAGE', width: 'w-[10rem]' },
  { key: 'age', label: 'PANEL.IN_STAGE', width: 'w-[9rem]' },
  { key: 'amount', label: 'AMOUNT_SHORT', width: 'w-[8rem]', numeric: true },
  { key: 'owner', label: 'OWNER', width: 'w-[12rem]' },
  { key: 'source', label: 'SOURCE', width: 'w-[8rem]' },
];
const NARROW_COLUMNS = ['name', 'stage', 'amount'];
const columns = computed(() =>
  props.narrow
    ? COLUMNS.filter(({ key }) => NARROW_COLUMNS.includes(key))
    : COLUMNS
);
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
  t('SALES_PIPELINE.STALE', { days: row.daysInStage, count: row.daysInStage });
const staleTooltip = row =>
  row.stale
    ? { content: staleText(row), popperClass: CHAT_ACTION_TOOLTIP_CLASS }
    : null;
</script>

<template>
  <div>
    <ul class="m-0 flex list-none flex-col gap-2 p-0 md:hidden">
      <li v-for="row in opportunities" :key="row.id">
        <button
          type="button"
          class="flex w-full flex-col gap-1.5 rounded-lg px-2.5 py-2 text-start text-[0.8125rem] leading-[1.125rem] text-n-slate-12"
          :class="CRM_RAISED_SURFACE"
          @click="emit('open', row.id)"
        >
          <span class="flex w-full min-w-0 items-center gap-2">
            <Avatar
              :name="row.contact.name"
              :src="row.contact.thumbnail"
              :size="22"
              hide-offline-status
              rounded-full
            />
            <span class="min-w-0 flex-1 truncate font-medium">
              {{ row.contact.name }}
            </span>
            <span
              class="shrink-0 tabular-nums"
              :class="row.amount == null ? 'text-n-slate-11' : 'font-medium'"
            >
              {{ amount(row) }}
            </span>
          </span>
          <span
            class="flex w-full min-w-0 items-center gap-2 text-xs text-n-slate-11"
          >
            <StageBadge :stage="row.stage" />
            <span
              class="shrink-0"
              :class="row.stale ? 'text-n-amber-12 dark:text-n-amber-11' : ''"
            >
              {{ age(row) }}
            </span>
            <span class="ms-auto min-w-0 truncate">{{ owner(row) }}</span>
          </span>
        </button>
      </li>
    </ul>
    <div
      class="max-md:!hidden"
      :class="[COMPACT_TABLE_SHELL, LINE]"
      data-sales-table
    >
      <table
        class="w-full table-fixed border-separate border-spacing-0"
        :class="narrow ? '' : 'min-w-[59rem]'"
      >
        <thead>
          <tr>
            <th
              v-for="column in columns"
              :key="column.key"
              scope="col"
              class="z-[2]"
              :class="[
                COMPACT_TABLE_HEAD,
                LINE,
                column.width,
                column.numeric ? '!text-end' : '',
              ]"
            >
              {{ $t(`SALES_PIPELINE.${column.label}`) }}
            </th>
          </tr>
        </thead>
        <tbody>
          <tr
            v-for="row in opportunities"
            :key="row.id"
            role="button"
            tabindex="0"
            class="text-[0.8125rem] leading-[1.125rem] text-n-slate-12"
            :class="COMPACT_TABLE_ROW"
            :aria-label="
              $t('SALES_PIPELINE.DETAILS_FOR', { name: row.contact.name })
            "
            @click="emit('open', row.id)"
            @keydown.enter="emit('open', row.id)"
            @keydown.space.prevent="emit('open', row.id)"
          >
            <td
              v-for="column in columns"
              :key="column.key"
              :class="[
                COMPACT_TABLE_CELL,
                LINE,
                compactCellBackground(row.id === selectedId),
                column.numeric ? 'text-end tabular-nums' : '',
              ]"
            >
              <div
                v-if="column.key === 'name'"
                class="flex min-w-0 items-center gap-2"
              >
                <Avatar
                  :name="row.contact.name"
                  :src="row.contact.thumbnail"
                  :size="24"
                  hide-offline-status
                  class="shrink-0"
                />
                <span class="truncate font-medium">{{ row.contact.name }}</span>
              </div>
              <div v-else-if="column.key === 'stage'" class="flex min-w-0">
                <StageBadge :stage="row.stage" />
              </div>
              <span
                v-else-if="column.key === 'age'"
                v-tooltip.bottom="staleTooltip(row)"
                :class="row.stale ? 'text-n-amber-12 dark:text-n-amber-11' : ''"
              >
                {{ age(row) }}
                <span v-if="row.stale" class="sr-only">{{
                  staleText(row)
                }}</span>
              </span>
              <span
                v-else-if="column.key === 'amount'"
                :class="row.amount == null ? 'text-n-slate-11' : ''"
              >
                {{ amount(row) }}
              </span>
              <span
                v-else-if="column.key === 'owner'"
                class="block truncate"
                :class="row.assignee ? '' : 'text-n-slate-11'"
              >
                {{ owner(row) }}
              </span>
              <template v-else>
                {{ $t(`SALES_PIPELINE.SOURCES.${row.source}`) }}
              </template>
            </td>
          </tr>
        </tbody>
      </table>
    </div>
  </div>
</template>
