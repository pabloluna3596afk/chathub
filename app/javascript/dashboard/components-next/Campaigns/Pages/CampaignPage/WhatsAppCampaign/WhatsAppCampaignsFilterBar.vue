<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import ListToolbar from 'dashboard/components-next/list-toolbar/ListToolbar.vue';

const props = defineProps({
  campaigns: { type: Array, default: () => [] },
  inboxes: { type: Array, default: () => [] },
  filteredCount: { type: Number, default: 0 },
});
const emit = defineEmits(['clearFilters']);
const searchQuery = defineModel('searchQuery', { type: String, default: '' });
const statusFilter = defineModel('statusFilter', {
  type: String,
  default: 'all',
});
const inboxId = defineModel('inboxId', { type: Number, default: null });
const { t } = useI18n();
const statuses = ['draft', 'active', 'processing', 'completed'];
const filters = computed(() => [
  {
    key: 'status',
    label: t('CAMPAIGN.WHATSAPP.LIST.COLUMNS.STATUS'),
    icon: 'i-lucide-circle-check',
    value: statusFilter.value,
    defaultValue: 'all',
    options: [
      { value: 'all', label: t('CAMPAIGN.WHATSAPP.LIST.FILTERS.ALL') },
      ...statuses.map(value => ({
        value,
        label: t(`CAMPAIGN.WHATSAPP.LIST.STATUS.${value.toUpperCase()}`),
      })),
    ],
  },
  ...(props.inboxes.length > 1
    ? [
        {
          key: 'inbox',
          label: t('CAMPAIGN.WHATSAPP.LIST.COLUMNS.INBOX'),
          icon: 'i-lucide-inbox',
          value: inboxId.value,
          defaultValue: null,
          options: [
            {
              value: null,
              label: t('CAMPAIGN.WHATSAPP.LIST.FILTERS.INBOX_ALL'),
            },
            ...props.inboxes.map(inbox => ({
              value: inbox.id,
              label: inbox.name,
            })),
          ],
        },
      ]
    : []),
]);
const changeFilter = (key, value) => {
  if (key === 'status') statusFilter.value = value;
  if (key === 'inbox') inboxId.value = value;
};
</script>

<template>
  <ListToolbar
    v-model:search-query="searchQuery"
    :search-placeholder="t('CAMPAIGN.WHATSAPP.LIST.FILTERS.SEARCH_PLACEHOLDER')"
    :filters="filters"
    :count="filteredCount"
    :total-label="
      t('CAMPAIGN.WHATSAPP.LIST.COUNT', campaigns.length, {
        count: campaigns.length,
      })
    "
    @filter-change="changeFilter"
    @clear="emit('clearFilters')"
  />
</template>
