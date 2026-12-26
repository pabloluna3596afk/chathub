<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';
defineProps({
  rows: { type: Array, default: () => [] },
  isLoading: { type: Boolean, default: false },
});
const emit = defineEmits(['edit', 'delete']);
const { t } = useI18n();
const columns = computed(() => [
  {
    key: 'title',
    label: t('INTEGRATION_SETTINGS.DASHBOARD_APPS.LIST.TABLE_HEADER.NAME'),
  },
  {
    key: 'url',
    label: t('INTEGRATION_SETTINGS.DASHBOARD_APPS.LIST.TABLE_HEADER.ENDPOINT'),
    value: row => row.content[0].url,
  },
]);
const rowActions = () => [
  {
    action: 'edit',
    label: t('INTEGRATION_SETTINGS.DASHBOARD_APPS.LIST.EDIT_TOOLTIP'),
    icon: 'i-lucide-pencil',
  },
  {
    action: 'delete',
    label: t('INTEGRATION_SETTINGS.DASHBOARD_APPS.LIST.DELETE_TOOLTIP'),
    icon: 'i-lucide-trash',
  },
];
const handleAction = ({ row, action }) => {
  if (action === 'edit') emit('edit', row);
  if (action === 'delete') emit('delete', row);
};
</script>

<template>
  <CompactTable
    :label="$t('INTEGRATION_SETTINGS.DASHBOARD_APPS.TITLE')"
    :columns="columns"
    :rows="rows"
    :row-label="row => row.title"
    :row-actions="rowActions"
    :is-loading="isLoading"
    @action="handleAction"
  >
    <template #meta="{ row }">{{ row.content[0].url }}</template>
  </CompactTable>
</template>
