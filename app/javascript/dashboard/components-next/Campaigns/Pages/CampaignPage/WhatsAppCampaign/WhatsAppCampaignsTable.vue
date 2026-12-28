<script setup>
import { computed } from 'vue';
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
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';

const props = defineProps({
  campaigns: {
    type: Array,
    required: true,
  },
  emptyMessage: {
    type: String,
    default: '',
  },
});

const emit = defineEmits(['showDetail', 'edit', 'delete', 'analytics']);

const EMPTY = '--';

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

const audienceLabel = stats => {
  const count = campaignAudienceCount(stats);
  return count || EMPTY;
};

const deliveredLabel = stats => {
  if (!stats || !campaignAudienceCount(stats)) return EMPTY;
  return campaignDeliveredCount(stats);
};

const columns = computed(() => [
  {
    key: 'title',
    label: t('CAMPAIGN.WHATSAPP.LIST.COLUMNS.TITLE'),
    class: 'w-[30%]',
  },
  {
    key: 'status',
    label: t('CAMPAIGN.WHATSAPP.LIST.COLUMNS.STATUS'),
    class: 'w-[14%]',
  },
  {
    key: 'inbox',
    label: t('CAMPAIGN.WHATSAPP.LIST.COLUMNS.INBOX'),
    class: 'w-[18%]',
  },
  {
    key: 'scheduled_at',
    label: t('CAMPAIGN.WHATSAPP.LIST.COLUMNS.DATE'),
    value: row => formatDate(row.scheduled_at),
  },
  {
    key: 'audience',
    label: t('CAMPAIGN.WHATSAPP.LIST.COLUMNS.AUDIENCE'),
    numeric: true,
    class: 'w-[9%]',
    value: row => audienceLabel(row.execution_stats),
  },
  {
    key: 'delivered',
    label: t('CAMPAIGN.WHATSAPP.LIST.COLUMNS.DELIVERED'),
    numeric: true,
    class: 'w-[9%]',
    value: row => deliveredLabel(row.execution_stats),
  },
]);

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
  <CompactTable
    :columns="columns"
    :rows="props.campaigns"
    :label="t('CAMPAIGN.WHATSAPP.HEADER_TITLE')"
    :row-label="row => row.title"
    :row-actions="rowActions"
    :empty-message="emptyMessage"
    clickable
    @row-click="handleRowClick"
    @action="handleAction"
  >
    <template #cell-status="{ row }">
      <span
        class="inline-flex items-center h-5 px-1.5 text-xs font-medium rounded-md"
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
      {{ statusLabel(row.campaign_status) }}
    </template>
  </CompactTable>
</template>
