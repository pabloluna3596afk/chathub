<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { getI18nKey } from 'dashboard/routes/dashboard/settings/helper/settingsHelper';
import ShowMore from 'dashboard/components/widgets/ShowMore.vue';
import ListTable from 'dashboard/components-next/compact-table/ListTable.vue';
const props = defineProps({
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
    priority: 'essential',
    minWidth: 16,
    maxWidth: 28,
    name: true,
    key: 'endpoint',
    sortKey: 'endpoint',
    label: t('INTEGRATION_SETTINGS.WEBHOOK.LIST.TABLE_HEADER.NAME'),
    value: row => row.name || row.url,
  },
  {
    priority: 'extra',
    minWidth: 16,
    maxWidth: 28,
    name: true,
    subtitle: true,
    key: 'url',
    value: row => (row.name ? row.url : ''),
    sortKey: 'url',
    label: t('AGENT_BOTS.LIST.TABLE_HEADER.URL'),
  },
  {
    priority: 'useful',
    minWidth: 16,
    maxWidth: 28,
    name: true,
    subtitle: true,
    key: 'subscriptions',
    filter: {
      options: [...new Set(props.rows.flatMap(row => row.subscriptions))].map(
        value => ({
          value,
          label: subscribedEvents({ subscriptions: [value] }),
        })
      ),
      matches: (row, value) => row.subscriptions.includes(value),
    },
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
  <ListTable
    :count-label="
      count => t('INTEGRATION_SETTINGS.WEBHOOK.COUNT', { n: count })
    "
    :search-placeholder="t('INTEGRATION_SETTINGS.WEBHOOK.SEARCH_PLACEHOLDER')"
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
  </ListTable>
</template>
