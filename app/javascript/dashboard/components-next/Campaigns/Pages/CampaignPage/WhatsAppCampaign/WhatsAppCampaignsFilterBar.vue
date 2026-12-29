<script setup>
import { computed } from 'vue';
import { WHATSAPP_CAMPAIGN_COLUMNS } from './columns';
import { useI18n } from 'vue-i18n';
import { useMediaQuery } from '@vueuse/core';
import ListToolbar from 'dashboard/components-next/list-toolbar/ListToolbar.vue';

const props = defineProps({
  campaigns: { type: Array, default: () => [] },
  inboxes: { type: Array, default: () => [] },
  filteredCount: { type: Number, default: 0 },
  activeSort: { type: String, default: 'scheduled_at' },
  activeOrdering: { type: String, default: '-' },
});
const emit = defineEmits(['clearFilters', 'update:sort']);
const searchQuery = defineModel('searchQuery', { type: String, default: '' });
const statusFilter = defineModel('statusFilter', {
  type: String,
  default: 'all',
});
const inboxId = defineModel('inboxId', { type: Number, default: null });
const { t } = useI18n();
const isMobile = useMediaQuery('(max-width: 767px)');
const statuses = ['draft', 'active', 'processing', 'completed'];
const filters = computed(() => [
  ...(isMobile.value
    ? [
        {
          key: 'sort',
          label: t('CAMPAIGN.WHATSAPP.LIST.SORT'),
          icon: 'i-lucide-arrow-up-down',
          value: `${props.activeOrdering}${props.activeSort}`,
          defaultValue: '-scheduled_at',
          persistent: true,
          options: WHATSAPP_CAMPAIGN_COLUMNS.flatMap(column =>
            ['', '-'].map(order => ({
              value: `${order}${column.sortKey}`,
              label: `${t(column.label)} · ${order ? t('CAMPAIGN.WHATSAPP.LIST.DESCENDING') : t('CAMPAIGN.WHATSAPP.LIST.ASCENDING')}`,
            }))
          ),
        },
      ]
    : []),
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
  if (key === 'sort')
    emit('update:sort', {
      sort: value.replace(/^-/, ''),
      order: value.startsWith('-') ? '-' : '',
    });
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
