<script setup>
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useUISettings } from 'dashboard/composables/useUISettings';
import ListTable from 'dashboard/components-next/compact-table/ListTable.vue';
import { initialTableState } from 'dashboard/components-next/compact-table/useListTable';
import TeamIcon from 'next/TeamIcon.vue';

const { teams, teamMetrics } = defineProps({
  teams: {
    type: Array,
    default: () => [],
  },
  teamMetrics: {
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
const TEAM_TABLE_PAGE_SIZE_KEY = 'report_overview_team_table_page_size';

const getTeamMetrics = id =>
  teamMetrics.find(metrics => metrics.team_id === Number(id)) || {};

const tableData = computed(() =>
  teams
    .map(team => {
      const metric = getTeamMetrics(team.id);
      return {
        id: team.id,
        agent: team.name,
        team,
        open: metric.open || 0,
        unattended: metric.unattended || 0,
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
  perPage: uiSettings.value[TEAM_TABLE_PAGE_SIZE_KEY] || 10,
});
watch(
  () => state.value.perPage,
  pageSize => updateUISettings({ [TEAM_TABLE_PAGE_SIZE_KEY]: pageSize })
);

// The account language can arrive after this table is mounted.
const columns = computed(() => [
  {
    key: 'agent',
    label: t('OVERVIEW_REPORTS.TEAM_CONVERSATIONS.TABLE_HEADER.TEAM'),
    sortKey: 'agent',
    priority: 'essential',
    minWidth: 12,
    name: true,
    value: row => row.agent,
  },
  {
    key: 'open',
    label: t('OVERVIEW_REPORTS.TEAM_CONVERSATIONS.TABLE_HEADER.OPEN'),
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
    label: t('OVERVIEW_REPORTS.TEAM_CONVERSATIONS.TABLE_HEADER.UNATTENDED'),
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
        t('OVERVIEW_REPORTS.TEAM_CONVERSATIONS.COUNT', count, { n: count })
    "
    :label="t('OVERVIEW_REPORTS.TEAM_CONVERSATIONS.HEADER')"
    :columns="columns"
    :rows="tableData"
    :is-loading="isLoading"
    :empty-message="t('OVERVIEW_REPORTS.TEAM_CONVERSATIONS.NO_TEAMS')"
  >
    <template #leading="{ row }">
      <TeamIcon :team="row.team" />
    </template>
  </ListTable>
</template>
