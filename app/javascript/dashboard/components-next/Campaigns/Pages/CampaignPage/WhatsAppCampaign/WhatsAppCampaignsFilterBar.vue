<script setup>
import { computed } from 'vue';
import { WHATSAPP_CAMPAIGN_COLUMNS } from './columns';
import { useI18n } from 'vue-i18n';
import ListToolbar from 'dashboard/components-next/list-toolbar/ListToolbar.vue';

const props = defineProps({
  totalCount: { type: Number, default: 0 },
  showSort: { type: Boolean, default: true },
  inboxes: { type: Array, default: () => [] },
  filteredCount: { type: Number, default: 0 },
  activeSort: { type: String, default: 'scheduled_at' },
  sortVisible: { type: Boolean, default: false },
  activeOrdering: { type: String, default: '-' },
});
const emit = defineEmits(['clearFilters', 'update:sort']);
const searchQuery = defineModel('searchQuery', { type: String, default: '' });
const statusFilter = defineModel('statusFilter', {
  type: Array,
  default: () => [],
});
const inboxIds = defineModel('inboxIds', { type: Array, default: () => [] });
const { t } = useI18n();
const statuses = ['draft', 'active', 'processing', 'completed'];
const filters = computed(() => [
  ...(props.showSort
    ? [
        {
          key: 'sort',
          label: t('CAMPAIGN.WHATSAPP.LIST.SORT'),
          icon: 'i-lucide-arrow-up-down',
          value: `${props.activeOrdering}${props.activeSort}`,
          defaultValue: '-scheduled_at',
          persistent: true,
          showChip: !props.sortVisible,
          options: WHATSAPP_CAMPAIGN_COLUMNS.filter(
            column => column.key !== 'inbox' || props.inboxes.length > 1
          ).flatMap(column =>
            ['', '-'].map(order => ({
              value: `${order}${column.sortKey}`,
              label: `${t(column.label)} · ${t(`CAMPAIGN.WHATSAPP.LIST.SORT_DIRECTIONS.${column.sortType}.${order ? 'DESC' : 'ASC'}`)}`,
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
    multiple: true,
    options: [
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
          value: inboxIds.value,
          multiple: true,
          options: [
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
  if (key === 'inbox') inboxIds.value = value;
};
</script>

<template>
  <ListToolbar
    v-model:search-query="searchQuery"
    :search-placeholder="t('CAMPAIGN.WHATSAPP.LIST.FILTERS.SEARCH_PLACEHOLDER')"
    :filters="filters"
    responsive-filters
    has-footer
    :total-count="totalCount"
    :result-label="
      t('CAMPAIGN.WHATSAPP.LIST.SHOW_RESULTS', { count: filteredCount })
    "
    :count="filteredCount"
    :total-label="
      t('CAMPAIGN.WHATSAPP.LIST.COUNT', totalCount, {
        count: totalCount,
      })
    "
    @filter-change="changeFilter"
    @clear="emit('clearFilters')"
  />
</template>
