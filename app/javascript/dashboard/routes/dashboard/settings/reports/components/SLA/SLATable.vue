<script setup>
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import Avatar from 'next/avatar/Avatar.vue';
import CardLabels from 'dashboard/components/widgets/conversation/conversationCardComponents/CardLabels.vue';
import ListTable from 'dashboard/components-next/compact-table/ListTable.vue';
import { initialTableState } from 'dashboard/components-next/compact-table/useListTable';
import SLAViewDetails from './SLAViewDetails.vue';

const props = defineProps({
  slaReports: { type: Array, default: () => [] },
  totalCount: { type: Number, default: 0 },
  currentPage: { type: Number, default: 1 },
  pageSize: { type: Number, default: 25 },
  isLoading: { type: Boolean, default: false },
});
const emit = defineEmits(['pageChange']);

const { t } = useI18n();

// The server pages and filters this list, so the page lives in the parent's request.
const state = ref({
  ...initialTableState(),
  page: props.currentPage,
  perPage: props.pageSize,
});
watch(
  () => props.currentPage,
  page => {
    if (state.value.page !== page) state.value = { ...state.value, page };
  }
);
watch(
  () => state.value.page,
  page => {
    if (page !== props.currentPage) emit('pageChange', page);
  }
);

const rows = computed(() =>
  props.slaReports.map(report => ({
    id: report.applied_sla.id,
    conversationId: report.conversation.id,
    contact: report.conversation.contact || {},
    policy: report.applied_sla.sla_name,
    assignee: report.conversation.assignee,
    labels: report.conversation.labels
      ? report.conversation.labels.split(',').map(item => item.trim())
      : [],
    events: report.sla_events,
  }))
);

const conversationRoute = row => ({
  name: 'inbox_conversation',
  params: { conversation_id: row.conversationId },
});

const columns = computed(() => [
  {
    key: 'conversation',
    label: t('SLA_REPORTS.TABLE.HEADER.CONVERSATION'),
    priority: 'essential',
    minWidth: 14,
    name: true,
    value: row => `#${row.conversationId} ${row.contact.name || ''}`.trim(),
  },
  {
    key: 'policy',
    label: t('SLA_REPORTS.TABLE.HEADER.POLICY'),
    priority: 'essential',
    minWidth: 10,
    maxWidth: 16,
    value: row => row.policy,
  },
  {
    key: 'agent',
    label: t('SLA_REPORTS.TABLE.HEADER.AGENT'),
    priority: 'useful',
    minWidth: 10,
    maxWidth: 16,
    value: row => row.assignee?.name || '---',
  },
  {
    key: 'details',
    label: t('SLA_REPORTS.TABLE.VIEW_DETAILS'),
    // The cell already says it; the header stays for screen readers only.
    srOnlyLabel: true,
    priority: 'essential',
    minWidth: 8,
    maxWidth: 12,
  },
]);
</script>

<template>
  <ListTable
    v-model:state="state"
    server-side
    :searchable="false"
    :per-page-options="[]"
    :label="$t('SLA_REPORTS.HEADER')"
    :columns="columns"
    :rows="rows"
    :total="totalCount"
    :is-loading="isLoading"
    :count-label="count => $t('SLA_REPORTS.COUNT', { n: count })"
    :empty-message="$t('SLA_REPORTS.NO_RECORDS')"
  >
    <template #title="{ row }">
      <span class="inline-flex min-w-0 items-center gap-2">
        <router-link :to="conversationRoute(row)" class="ui-link shrink-0">
          {{ `#${row.conversationId}` }}
        </router-link>
        <span class="shrink-0 text-n-slate-11">
          {{ $t('SLA_REPORTS.WITH') }}
        </span>
        <Avatar
          :name="row.contact.name"
          :src="row.contact.thumbnail"
          :size="20"
          rounded-full
        />
        <span class="truncate text-n-slate-12">{{ row.contact.name }}</span>
      </span>
    </template>
    <template #title-note="{ row }">
      <CardLabels
        v-if="row.labels.length"
        :conversation-id="row.conversationId"
        :conversation-labels="row.labels"
      />
    </template>
    <template #cell-agent="{ row }">
      <span v-if="row.assignee" class="inline-flex min-w-0 items-center gap-2">
        <Avatar
          :name="row.assignee.name"
          :src="row.assignee.thumbnail"
          :size="20"
          rounded-full
        />
        <span class="truncate">{{ row.assignee.name }}</span>
      </span>
      <span v-else class="text-n-slate-11">---</span>
    </template>
    <template #cell-details="{ row }">
      <SLAViewDetails :sla-events="row.events" />
    </template>
    <template #card-status="{ row }">
      <span class="block truncate">
        {{ $t('SLA_REPORTS.TABLE.HEADER.POLICY') }} {{ row.policy }}
      </span>
      <span class="block truncate">
        {{ $t('SLA_REPORTS.TABLE.HEADER.AGENT') }}
        {{ row.assignee?.name || '---' }}
      </span>
      <SLAViewDetails :sla-events="row.events" mobile />
    </template>
  </ListTable>
</template>
