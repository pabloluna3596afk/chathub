<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { getI18nKey } from 'dashboard/routes/dashboard/settings/helper/settingsHelper';
import ShowMore from 'dashboard/components/widgets/ShowMore.vue';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';
defineProps({
  rows: { type: Array, default: () => [] },
  emptyMessage: { type: String, default: '' },
  isLoading: { type: Boolean, default: false },
});
const emit = defineEmits(['edit', 'delete']);
const { t } = useI18n();
const subscribedEvents = row =>
  row.subscriptions
    .map(event =>
      t(
        getI18nKey(
          'INTEGRATION_SETTINGS.WEBHOOK.FORM.SUBSCRIPTIONS.EVENTS',
          event
        )
      )
    )
    .join(', ');
const columns = computed(() => [
  {
    key: 'endpoint',
    label: t('INTEGRATION_SETTINGS.WEBHOOK.LIST.TABLE_HEADER.WEBHOOK_ENDPOINT'),
    value: row => row.name || row.url,
  },
  { key: 'url', label: t('AGENT_BOTS.LIST.TABLE_HEADER.URL') },
  {
    key: 'subscriptions',
    label: t('INTEGRATION_SETTINGS.WEBHOOK.SUBSCRIBED_EVENTS'),
    value: subscribedEvents,
  },
]);
const rowActions = () => [
  {
    action: 'edit',
    label: t('INTEGRATION_SETTINGS.WEBHOOK.EDIT.BUTTON_TEXT'),
    icon: 'i-lucide-pencil',
  },
  {
    action: 'delete',
    label: t('INTEGRATION_SETTINGS.WEBHOOK.DELETE.BUTTON_TEXT'),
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
    :label="$t('INTEGRATION_SETTINGS.WEBHOOK.HEADER')"
    :columns="columns"
    :rows="rows"
    :row-label="row => row.name || row.url"
    :row-actions="rowActions"
    :is-loading="isLoading"
    :empty-message="emptyMessage"
    @action="handleAction"
  >
    <template #cell-subscriptions="{ row }">
      <ShowMore :text="subscribedEvents(row)" :limit="60" />
    </template>
    <template #meta="{ row }">
      {{ row.url }} &middot;
      <ShowMore :text="subscribedEvents(row)" :limit="60" />
    </template>
  </CompactTable>
</template>
