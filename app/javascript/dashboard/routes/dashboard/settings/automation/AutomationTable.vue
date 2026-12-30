<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useExactTimestamp } from 'shared/composables/useExactTimestamp';
import { formatDelay } from 'dashboard/helper/automationHelper';
import { summarizeTimeWindow } from 'dashboard/helper/timeWindow';
import ListTable from 'dashboard/components-next/compact-table/ListTable.vue';
import ToggleSwitch from 'dashboard/components-next/switch/Switch.vue';

const props = defineProps({
  rows: { type: Array, default: () => [] },
  loading: { type: Object, default: () => ({}) },
  isLoading: { type: Boolean, default: false },
  emptyMessage: { type: String, default: '' },
});
const emit = defineEmits(['toggle', 'edit', 'delete', 'clone']);
const { t } = useI18n();
const exactTimestamp = useExactTimestamp();
const createdOnLabel = row => exactTimestamp(row.created_on);
const timeWindowRowSummary = automation => {
  const condition = automation.conditions?.find(
    item => item.attribute_key === 'message_time_window'
  );
  if (!condition) return '';
  const summary = summarizeTimeWindow(
    condition.values?.[0] ?? condition.values,
    t
  );
  return t(
    condition.filter_operator === 'not_equal_to'
      ? 'AUTOMATION.TIME_WINDOW.SUMMARY_ROW_OUT'
      : 'AUTOMATION.TIME_WINDOW.SUMMARY_ROW_IN',
    { summary }
  );
};
const columns = computed(() => [
  {
    priority: 'essential',
    minWidth: 14,
    maxWidth: 24,
    name: true,
    key: 'name',
    sortKey: 'name',
    label: t('AUTOMATION.LIST.TABLE_HEADER.NAME'),
  },
  {
    priority: 'extra',
    minWidth: 14,
    maxWidth: 24,
    name: true,
    subtitle: true,
    key: 'description',
    value: row =>
      [row.description, timeWindowRowSummary(row)].filter(Boolean).join(' · '),
    label: t('ATTRIBUTES_MGMT.LIST.TABLE_HEADER.DESCRIPTION'),
  },
  {
    priority: 'essential',
    minWidth: 6,
    maxWidth: 10,
    key: 'active',
    sortKey: 'active',
    value: row => row.active,
    cardValueVisible: () => true,
    filter: {
      options: [
        { value: true, label: t('CHOICE_TOGGLE.YES') },
        { value: false, label: t('CHOICE_TOGGLE.NO') },
      ],
    },
    label: t('AUTOMATION.LIST.TABLE_HEADER.ACTIVE'),
  },
  {
    priority: 'extra',
    minWidth: 14,
    maxWidth: 17,
    key: 'created_on',
    sortKey: 'created_on',
    sortValue: row => row.created_on,
    label: t('AUTOMATION.LIST.TABLE_HEADER.CREATED_ON'),

    value: row => createdOnLabel(row),
  },
]);
const rowActions = row => [
  {
    action: 'edit',
    label: t('AUTOMATION.FORM.EDIT'),
    icon: 'i-lucide-pencil',
    disabled: !!props.loading[row.id],
  },
  {
    action: 'clone',
    label: t('AUTOMATION.CLONE.TOOLTIP'),
    icon: 'i-lucide-copy',
    disabled: !!props.loading[row.id],
  },
  {
    action: 'delete',
    label: t('AUTOMATION.FORM.DELETE'),
    icon: 'i-lucide-trash',
    disabled: !!props.loading[row.id],
  },
];
const toggle = (row, active) =>
  emit('toggle', { id: row.id, name: row.name, status: !active });
const handleAction = ({ row, action }) => {
  if (action === 'edit') emit('edit', row);
  if (action === 'clone') emit('clone', row);
  if (action === 'delete') emit('delete', row);
};
</script>

<template>
  <ListTable
    :count-label="count => t('AUTOMATION.COUNT', { n: count })"
    :search-placeholder="t('AUTOMATION.SEARCH_PLACEHOLDER')"
    :label="$t('AUTOMATION.HEADER')"
    :columns="columns"
    :rows="rows"
    :is-loading="isLoading"
    :empty-message="emptyMessage"
    :row-actions="rowActions"
    @action="handleAction"
  >
    <template #title-note="{ row }">
      <span
        v-if="row.execution_delay"
        class="shrink-0 rounded bg-n-alpha-2 px-1 text-xs text-n-slate-11"
      >
        {{
          $t('AUTOMATION.LIST.DELAY_BADGE', {
            delay: formatDelay(row.execution_delay),
          })
        }}
      </span>
    </template>
    <template #cell-description="{ row }">
      <span class="block truncate">{{ row.description }}</span>
      <span v-if="timeWindowRowSummary(row)" class="block truncate text-xs">{{
        timeWindowRowSummary(row)
      }}</span>
    </template>
    <template #meta="{ row }">
      {{ row.description }}
      <span v-if="row.execution_delay">
        &middot;
        {{
          $t('AUTOMATION.LIST.DELAY_BADGE', {
            delay: formatDelay(row.execution_delay),
          })
        }}</span
      >
      <span class="block">{{ timeWindowRowSummary(row) }}</span>
      <span>{{ createdOnLabel(row) }}</span>
    </template>
    <template #cell-active="{ row }">
      <ToggleSwitch
        :model-value="row.active"
        :aria-label="row.name"
        @update:model-value="toggle(row, $event)"
      />
    </template>
    <template #trailing="{ row }">
      <ToggleSwitch
        :model-value="row.active"
        :aria-label="row.name"
        @update:model-value="toggle(row, $event)"
      />
    </template>
  </ListTable>
</template>
