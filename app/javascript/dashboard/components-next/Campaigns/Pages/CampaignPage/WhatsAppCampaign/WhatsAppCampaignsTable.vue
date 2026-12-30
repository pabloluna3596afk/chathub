<script setup>
import { computed } from 'vue';
import { WHATSAPP_CAMPAIGN_COLUMNS } from './columns';
import { useI18n } from 'vue-i18n';
import { useConfig } from 'dashboard/composables/useConfig';
import { getInboxIconByType } from 'dashboard/helper/inbox';
import { useCampaignTime } from 'dashboard/composables/useCampaignTime';
import {
  campaignAudienceCount,
  campaignDeliveredCount,
} from 'dashboard/helper/campaignDeliveryRate';
import { canShowWhatsAppCampaignAnalytics } from 'dashboard/helper/whatsappCampaignAnalytics';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import ListTable from 'dashboard/components-next/compact-table/ListTable.vue';
import { includesText } from 'shared/helpers/textSearch';

const props = defineProps({
  campaigns: {
    type: Array,
    required: true,
  },
  emptyMessage: {
    type: String,
    default: '',
  },
  showInbox: { type: Boolean, default: true },
  isUpdating: { type: Boolean, default: false },
  inboxes: { type: Array, default: () => [] },
});
const emit = defineEmits(['showDetail', 'edit', 'delete', 'analytics']);

const state = defineModel('state', { type: Object, default: null });

const EMPTY = null;

const EDIT_STATUSES = ['draft', 'active'];
const ANALYTICS_STATUSES = ['processing', 'completed'];

const STATUS_LABEL_KEYS = {
  draft: 'CAMPAIGN.WHATSAPP.LIST.STATUS.DRAFT',
  active: 'CAMPAIGN.WHATSAPP.LIST.STATUS.ACTIVE',
  processing: 'CAMPAIGN.WHATSAPP.LIST.STATUS.PROCESSING',
  completed: 'CAMPAIGN.WHATSAPP.LIST.STATUS.COMPLETED',
};

const { t } = useI18n();
const { formatCampaignTime } = useCampaignTime();
const { isEnterprise } = useConfig();

const statusLabel = status => {
  const key = STATUS_LABEL_KEYS[status];
  return key ? t(key) : status;
};

const statusClass = status => {
  const map = {
    draft: 'bg-n-slate-3 text-n-slate-11',
    active: 'bg-n-teal-3 text-n-teal-11',
    processing: 'bg-n-amber-3 text-n-amber-11',
    completed: 'bg-n-slate-3 text-n-slate-12',
  };
  return map[status] || map.draft;
};

const inboxIcon = inbox => {
  if (!inbox) return '';
  return getInboxIconByType(
    inbox.channel_type,
    inbox.medium,
    'fill',
    inbox.voice_enabled
  );
};

const formatDate = scheduledAt => {
  if (!scheduledAt) return EMPTY;
  return formatCampaignTime(scheduledAt);
};

const deliveredLabel = stats => {
  if (!stats || !campaignAudienceCount(stats)) return EMPTY;
  return t('CAMPAIGN.WHATSAPP.LIST.DELIVERED_OF', {
    delivered: campaignDeliveredCount(stats),
    total: campaignAudienceCount(stats),
  });
};

const columnValues = {
  status: row => statusLabel(row.campaign_status),
  inbox: row => row.inbox?.name,
  scheduled_at: row => formatDate(row.scheduled_at),
  delivered: row =>
    ANALYTICS_STATUSES.includes(row.campaign_status)
      ? deliveredLabel(row.execution_stats)
      : EMPTY,
};
const columnFilters = computed(() => ({
  status: {
    icon: 'i-lucide-circle-check',
    value: row => row.campaign_status,
    options: Object.keys(STATUS_LABEL_KEYS).map(value => ({
      value,
      label: statusLabel(value),
    })),
  },
  inbox: {
    icon: 'i-lucide-inbox',
    value: row => row.inbox?.id,
    options: props.inboxes.map(inbox => ({
      value: inbox.id,
      label: inbox.name,
    })),
  },
}));
const columns = computed(() =>
  WHATSAPP_CAMPAIGN_COLUMNS.filter(
    column => column.key !== 'inbox' || props.showInbox
  ).map(column => ({
    ...column,
    label: t(column.label),
    value: columnValues[column.key],
    filter: columnFilters.value[column.key],
  }))
);
const searchCampaigns = (records, query) =>
  records.filter(campaign => includesText(campaign.title, query));
const campaignCount = count =>
  t('CAMPAIGN.WHATSAPP.LIST.COUNT', count, { count });

const showAnalytics = campaign =>
  canShowWhatsAppCampaignAnalytics(campaign, isEnterprise);

const rowActions = campaign => [
  ...(showAnalytics(campaign)
    ? [
        {
          action: 'analytics',
          label: t('CAMPAIGN.WHATSAPP.LIST.VIEW_ANALYTICS'),
          icon: 'i-lucide-chart-no-axes-column',
        },
      ]
    : []),
  ...(EDIT_STATUSES.includes(campaign.campaign_status)
    ? [
        {
          action: 'edit',
          label: t('CAMPAIGN.WHATSAPP.LIST.EDIT'),
          icon: 'i-lucide-pencil',
        },
      ]
    : []),
  {
    action: 'delete',
    label: t('CAMPAIGN.WHATSAPP.LIST.DELETE'),
    icon: 'i-lucide-trash-2',
  },
];
const handleAction = ({ row, action }) => {
  if (action === 'analytics') emit('analytics', row);
  if (action === 'edit') emit('edit', row);
  if (action === 'delete') emit('delete', row);
};

const handleRowClick = campaign => {
  if (EDIT_STATUSES.includes(campaign.campaign_status)) {
    emit('edit', campaign);
    return;
  }
  if (ANALYTICS_STATUSES.includes(campaign.campaign_status)) {
    emit('showDetail', campaign);
  }
};
</script>

<template>
  <ListTable
    v-model:state="state"
    remote-sort
    :search="searchCampaigns"
    :search-placeholder="t('CAMPAIGN.WHATSAPP.LIST.FILTERS.SEARCH_PLACEHOLDER')"
    :count-label="campaignCount"
    :columns="columns"
    :rows="props.campaigns"
    :label="t('CAMPAIGN.WHATSAPP.HEADER_TITLE')"
    :row-label="row => row.title"
    :row-actions="rowActions"
    :empty-message="emptyMessage"
    :is-updating="isUpdating"
    clickable
    @row-click="handleRowClick"
    @action="handleAction"
  >
    <template #cell-status="{ row }">
      <span
        class="inline-flex whitespace-nowrap items-center h-5 px-1.5 text-xs font-medium rounded-md"
        :class="statusClass(row.campaign_status)"
      >
        {{ statusLabel(row.campaign_status) }}
      </span>
    </template>
    <template #cell-inbox="{ row }">
      <span v-if="row.inbox" class="flex min-w-0 items-center gap-1.5">
        <Icon :icon="inboxIcon(row.inbox)" class="shrink-0 size-3.5" />
        <span class="truncate">{{ row.inbox.name }}</span>
      </span>
    </template>
    <template #meta="{ row }">{{ row.inbox?.name }}</template>
    <template #trailing="{ row }">
      <div
        class="inline-flex whitespace-nowrap h-5 items-center rounded-md px-1.5 text-xs font-medium"
        :class="statusClass(row.campaign_status)"
      >
        {{ statusLabel(row.campaign_status) }}
      </div>
    </template>
  </ListTable>
</template>
