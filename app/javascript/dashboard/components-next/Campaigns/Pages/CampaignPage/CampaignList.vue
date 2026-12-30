<script setup>
import { computed } from 'vue';
import { createReusableTemplate } from '@vueuse/core';
import { useI18n } from 'vue-i18n';
import { useCampaignTime } from 'dashboard/composables/useCampaignTime';
import { useMessageFormatter } from 'shared/composables/useMessageFormatter';
import ListTable from 'dashboard/components-next/compact-table/ListTable.vue';

const props = defineProps({
  campaigns: { type: Array, required: true },
  isLiveChatType: { type: Boolean, default: false },
});
const emit = defineEmits(['edit', 'delete']);
const [DefineSummary, ReuseSummary] = createReusableTemplate();
const { t } = useI18n();
const { formatCampaignTime } = useCampaignTime();
const { formatMessage } = useMessageFormatter();
const EDIT_STATUSES = ['draft', 'active'];
const SMS_STATUS_KEYS = {
  draft: 'DRAFT',
  active: 'SCHEDULED',
  processing: 'PROCESSING',
  completed: 'COMPLETED',
};
const statusValue = row =>
  props.isLiveChatType ? row.enabled : row.campaign_status;
const statusLabel = row =>
  props.isLiveChatType
    ? t(
        `CAMPAIGN.LIVE_CHAT.CARD.STATUS.${row.enabled ? 'ENABLED' : 'DISABLED'}`
      )
    : t(`CAMPAIGN.SMS.CARD.STATUS.${SMS_STATUS_KEYS[row.campaign_status]}`);
const statusOptions = computed(() =>
  props.isLiveChatType
    ? [true, false].map(enabled => ({
        value: enabled,
        label: statusLabel({ enabled }),
      }))
    : Object.keys(SMS_STATUS_KEYS).map(campaign_status => ({
        value: campaign_status,
        label: statusLabel({ campaign_status }),
      }))
);
const inboxOptions = computed(() =>
  [
    ...new Map(props.campaigns.map(row => [row.inbox.id, row.inbox])).values(),
  ].map(inbox => ({ value: inbox.id, label: inbox.name }))
);
const columns = computed(() => [
  {
    key: 'title',
    label: t('CAMPAIGN.WHATSAPP.LIST.COLUMNS.TITLE'),
    sortKey: 'title',
    priority: 'essential',
    minWidth: 12,
    name: true,
  },
  {
    key: 'status',
    label: t('CAMPAIGN.WHATSAPP.LIST.COLUMNS.STATUS'),
    sortKey: 'status',
    value: statusLabel,
    priority: 'essential',
    minWidth: 9,
    maxWidth: 16,
    cardValueVisible: () => true,
    filter: { options: statusOptions.value, value: statusValue },
  },
  ...(!props.isLiveChatType
    ? [
        {
          key: 'scheduled_at',
          label: t('CAMPAIGN.WHATSAPP.LIST.COLUMNS.DATE'),
          value: row =>
            row.scheduled_at ? formatCampaignTime(row.scheduled_at) : '',
          sortValue: row => row.scheduled_at,
          sortKey: 'scheduled_at',
          priority: 'essential',
          minWidth: 12,
          maxWidth: 16,
          subtitle: true,
        },
      ]
    : []),
  ...(inboxOptions.value.length > 1
    ? [
        {
          key: 'inbox',
          label: t('CAMPAIGN.WHATSAPP.LIST.COLUMNS.INBOX'),
          value: row => row.inbox.name,
          sortKey: 'inbox',
          priority: 'extra',
          minWidth: 12,
          maxWidth: 16,
          subtitle: true,
          name: true,
          filter: { options: inboxOptions.value, value: row => row.inbox.id },
        },
      ]
    : []),
]);
const rowActions = row => [
  ...(props.isLiveChatType || EDIT_STATUSES.includes(row.campaign_status)
    ? [
        {
          action: 'edit',
          label: t('CAMPAIGN.WHATSAPP.LIST.EDIT'),
          icon: 'i-lucide-sliders-vertical',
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
  if (action === 'edit') emit('edit', row);
  if (action === 'delete') emit('delete', row);
};
</script>

<template>
  <DefineSummary v-slot="{ row }">
    <span v-if="isLiveChatType" class="block truncate text-xs text-n-slate-11">
      {{ t('CAMPAIGN.LIVE_CHAT.CARD.CAMPAIGN_DETAILS.SENT_BY') }}
      {{ row.sender?.name || t('CONVERSATION.SYSTEM') }}
    </span>
    <div
      v-dompurify-html="formatMessage(row.message, false, false, false)"
      class="min-w-0 truncate text-xs text-n-slate-11 [&>p]:mb-0"
    />
  </DefineSummary>
  <ListTable
    :columns="columns"
    :rows="campaigns"
    :label="
      t(
        isLiveChatType
          ? 'CAMPAIGN.LIVE_CHAT.HEADER_TITLE'
          : 'CAMPAIGN.SMS.HEADER_TITLE'
      )
    "
    :row-label="row => row.title"
    :row-actions="rowActions"
    :search-placeholder="t('CAMPAIGN.WHATSAPP.LIST.FILTERS.SEARCH_PLACEHOLDER')"
    :count-label="count => t('CAMPAIGN.WHATSAPP.LIST.COUNT', count, { count })"
    @action="handleAction"
  >
    <template #title-note="{ row }"><ReuseSummary :row="row" /></template>
    <template #card-status="{ row }"><ReuseSummary :row="row" /></template>
    <template #trailing="{ row }">
      <span class="whitespace-nowrap text-xs text-n-slate-11">{{
        statusLabel(row)
      }}</span>
    </template>
  </ListTable>
</template>
