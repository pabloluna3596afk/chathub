<script setup>
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useUISettings } from 'dashboard/composables/useUISettings';
import ListTable from 'dashboard/components-next/compact-table/ListTable.vue';
import { initialTableState } from 'dashboard/components-next/compact-table/useListTable';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';

const { agents, agentMetrics } = defineProps({
  agents: {
    type: Array,
    default: () => [],
  },
  agentMetrics: {
    type: Array,
    default: () => [],
  },
  isLoading: {
    type: Boolean,
    default: false,
  },
});

const { t } = useI18n();
const { uiSettings, updateUISettings } = useUISettings();

// UI Settings key for the page size of this table
const AGENT_TABLE_PAGE_SIZE_KEY = 'report_overview_agent_table_page_size';

const getAgentMetrics = id =>
  agentMetrics.find(metrics => metrics.assignee_id === Number(id)) || {};

const tableData = computed(() =>
  agents
    .map(agent => {
      const metric = getAgentMetrics(agent.id);
      return {
        id: agent.id,
        agent: agent.available_name || agent.name,
        email: agent.email,
        thumbnail: agent.thumbnail,
        open: metric.open || 0,
        unattended: metric.unattended || 0,
        status: agent.availability_status,
      };
    })
    .sort((a, b) => {
      // First sort by open tickets (descending)
      const openDiff = b.open - a.open;
      // If open tickets are equal, sort by name (ascending)
      if (openDiff === 0) {
        return a.agent.localeCompare(b.agent);
      }
      return openDiff;
    })
);

// A small live panel: no search, the same order, and the saved page size.
const state = ref({
  ...initialTableState(),
  sort: 'open',
  order: '-',
  perPage: uiSettings.value[AGENT_TABLE_PAGE_SIZE_KEY] || 10,
});
watch(
  () => state.value.perPage,
  pageSize => updateUISettings({ [AGENT_TABLE_PAGE_SIZE_KEY]: pageSize })
);

// The account language can arrive after this table is mounted.
const columns = computed(() => [
  {
    key: 'agent',
    label: t('OVERVIEW_REPORTS.AGENT_CONVERSATIONS.TABLE_HEADER.AGENT'),
    sortKey: 'agent',
    priority: 'essential',
    minWidth: 12,
    name: true,
    value: row => row.agent,
  },
  {
    key: 'open',
    label: t('OVERVIEW_REPORTS.AGENT_CONVERSATIONS.TABLE_HEADER.OPEN'),
    sortKey: 'open',
    priority: 'essential',
    numeric: true,
    minWidth: 8,
    maxWidth: 12,
    value: row => row.open,
    sortValue: row => row.open,
  },
  {
    key: 'unattended',
    label: t('OVERVIEW_REPORTS.AGENT_CONVERSATIONS.TABLE_HEADER.UNATTENDED'),
    sortKey: 'unattended',
    priority: 'essential',
    numeric: true,
    minWidth: 8,
    maxWidth: 12,
    value: row => row.unattended,
    sortValue: row => row.unattended,
  },
]);
</script>

<template>
  <ListTable
    v-model:state="state"
    compact
    :searchable="false"
    :per-page-options="[10, 20, 50, 100]"
    :count-label="
      count =>
        t('OVERVIEW_REPORTS.AGENT_CONVERSATIONS.COUNT', count, { n: count })
    "
    :label="t('OVERVIEW_REPORTS.AGENT_CONVERSATIONS.HEADER')"
    :columns="columns"
    :rows="tableData"
    :is-loading="isLoading"
    :empty-message="t('OVERVIEW_REPORTS.AGENT_CONVERSATIONS.NO_AGENTS')"
  >
    <template #leading="{ row, size }">
      <Avatar
        :src="row.thumbnail"
        :name="row.agent"
        :status="row.status"
        :size="size"
        hide-offline-status
        rounded-full
      />
    </template>
    <template #title-note="{ row }">
      <span class="min-w-0 truncate text-n-slate-11">{{ row.email }}</span>
    </template>
  </ListTable>
</template>
