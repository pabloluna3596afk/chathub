<script setup>
import OverviewReportFilters from './OverviewReportFilters.vue';
import { formatTime } from '@chatwoot/utils';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { useAlert } from 'dashboard/composables';
import { generateFileName } from 'dashboard/helper/downloadHelper';
import { computed, onMounted, ref } from 'vue';
import { useRoute } from 'vue-router';
import { useSessionStorage } from '@vueuse/core';
import { useI18n } from 'vue-i18n';
import ListTable from 'dashboard/components-next/compact-table/ListTable.vue';
import { initialTableState } from 'dashboard/components-next/compact-table/useListTable';
import { includesText } from 'shared/helpers/textSearch';
import SummaryReportLink from './SummaryReportLink.vue';
import { useAccount } from 'dashboard/composables/useAccount';

const props = defineProps({
  type: {
    type: String,
    default: 'account',
  },
  getterKey: {
    type: String,
    default: '',
  },
  actionKey: {
    type: String,
    default: '',
  },
  summaryKey: {
    type: String,
    default: '',
  },
  fetchItemsKey: {
    type: String,
    required: true,
  },
});

const searchByName = (rows, query) =>
  rows.filter(row => includesText(row.name, query));

const store = useStore();

const from = ref(0);
const to = ref(0);
const businessHours = ref(false);

const flagMap = {
  agent: 'isFetchingAgentSummaryReports',
  inbox: 'isFetchingInboxSummaryReports',
  team: 'isFetchingTeamSummaryReports',
  label: 'isFetchingLabelSummaryReports',
};

const uiFlags = useMapGetter('summaryReports/getUIFlags');
const isLoading = computed(() => uiFlags.value[flagMap[props.type]] ?? false);

const rowItems = useMapGetter([props.getterKey]) || [];
const reportMetrics = useMapGetter([props.summaryKey]) || [];

const getMetrics = id =>
  reportMetrics.value.find(metrics => metrics.id === Number(id)) || {};
const { t } = useI18n();
const { currentAccount } = useAccount();

const renderAvgTime = value => (value ? formatTime(value) : '--');
const renderCount = value =>
  value || value === 0 ? Number(value).toLocaleString() : '--';

const tableData = computed(() => {
  const rows = rowItems.value.map(row => {
    const rowMetrics = getMetrics(row.id);
    const {
      conversationsCount = 0,
      avgFirstResponseTime = 0,
      avgResolutionTime = 0,
      avgReplyTime = 0,
      resolvedConversationsCount = 0,
    } = rowMetrics;
    return {
      id: row.id,
      name: row.name ?? row.title,
      thumbnail: row.thumbnail,
      type: props.type,
      conversationsCount: Number(conversationsCount || 0),
      avgFirstResponseTime: Number(avgFirstResponseTime || 0),
      avgReplyTime: Number(avgReplyTime || 0),
      avgResolutionTime: Number(avgResolutionTime || 0),
      resolutionsCount: Number(resolvedConversationsCount || 0),
      conversationsCountDisplay: renderCount(conversationsCount),
      avgFirstResponseTimeDisplay: renderAvgTime(avgFirstResponseTime),
      avgReplyTimeDisplay: renderAvgTime(avgReplyTime),
      avgResolutionTimeDisplay: renderAvgTime(avgResolutionTime),
      resolutionsCountDisplay: renderCount(resolvedConversationsCount),
    };
  });

  const totalConversations = rows.reduce(
    (sum, row) => sum + row.conversationsCount,
    0
  );

  const withShare = rows.map(row => {
    const share =
      totalConversations > 0
        ? Math.round((row.conversationsCount / totalConversations) * 1000) / 10
        : 0;
    return {
      ...row,
      sharePercent: share,
      sharePercentDisplay: `${share}%`,
    };
  });

  const ranked = [...withShare].sort(
    (a, b) => b.conversationsCount - a.conversationsCount
  );
  const rankById = new Map(ranked.map((row, index) => [row.id, index + 1]));
  const rowCount = withShare.length;

  return withShare.map(row => {
    const rank = rankById.get(row.id) || 0;
    return {
      ...row,
      rank,
      isTop: rank > 0 && rank <= 3,
      isBottom: rank > 0 && rowCount > 6 && rank > rowCount - 3,
    };
  });
});

// The best positions stand out and the last ones fade, as before.
const shareClass = row => {
  if (row.isTop) return 'font-medium text-n-teal-11';
  return row.isBottom ? 'text-n-slate-10' : '';
};
const shown = value => (value === '--' ? null : value);
const column = (key, labelKey, helpKey, extra = {}) => ({
  key,
  label: t(labelKey),
  help: t(helpKey),
  sortKey: key,
  numeric: true,
  minWidth: 8,
  maxWidth: 12,
  // An empty value stays blank: the table says so for screen readers.
  value: row => shown(row[`${key}Display`]),
  sortValue: row => row[key],
  ...extra,
});

// The name opens the report; what does not fit goes away from the right.
const columns = computed(() => [
  {
    key: 'name',
    label: t(`SUMMARY_REPORTS.${props.type.toUpperCase()}`),
    sortKey: 'name',
    priority: 'essential',
    minWidth: 12,
    name: true,
    value: row => row.name,
  },
  {
    key: 'rank',
    label: t('SUMMARY_REPORTS.RANK'),
    help: t('SUMMARY_REPORTS.HELP.RANK'),
    sortKey: 'rank',
    priority: 'useful',
    numeric: true,
    minWidth: 8,
    maxWidth: 12,
    value: row => row.rank,
  },
  column(
    'conversationsCount',
    'SUMMARY_REPORTS.CONVERSATIONS',
    'SUMMARY_REPORTS.HELP.CONVERSATIONS',
    { priority: 'essential' }
  ),
  column(
    'sharePercent',
    'SUMMARY_REPORTS.SHARE',
    'SUMMARY_REPORTS.HELP.SHARE',
    { priority: 'useful' }
  ),
  column(
    'avgFirstResponseTime',
    'SUMMARY_REPORTS.AVG_FIRST_RESPONSE_TIME',
    'SUMMARY_REPORTS.HELP.AVG_FIRST_RESPONSE_TIME',
    { priority: 'useful' }
  ),
  column(
    'avgResolutionTime',
    'SUMMARY_REPORTS.AVG_RESOLUTION_TIME',
    'SUMMARY_REPORTS.HELP.AVG_RESOLUTION_TIME',
    { priority: 'useful' }
  ),
  column(
    'avgReplyTime',
    'SUMMARY_REPORTS.AVG_REPLY_TIME',
    'SUMMARY_REPORTS.HELP.AVG_REPLY_TIME',
    { priority: 'extra' }
  ),
  column(
    'resolutionsCount',
    'SUMMARY_REPORTS.RESOLUTION_COUNT',
    'SUMMARY_REPORTS.HELP.RESOLUTION_COUNT',
    { priority: 'extra' }
  ),
]);
const cardMetrics = [
  ['SUMMARY_REPORTS.RANK', 'rank'],
  ['SUMMARY_REPORTS.CONVERSATIONS', 'conversationsCountDisplay'],
  ['SUMMARY_REPORTS.SHARE', 'sharePercentDisplay'],
  ['SUMMARY_REPORTS.AVG_FIRST_RESPONSE_TIME', 'avgFirstResponseTimeDisplay'],
  ['SUMMARY_REPORTS.AVG_RESOLUTION_TIME', 'avgResolutionTimeDisplay'],
  ['SUMMARY_REPORTS.AVG_REPLY_TIME', 'avgReplyTimeDisplay'],
  ['SUMMARY_REPORTS.RESOLUTION_COUNT', 'resolutionsCountDisplay'],
];

// Same list, same default order (most conversations first), kept per report.
const route = useRoute();
const state = useSessionStorage(`list-table:${route.path}:summary`, {
  ...initialTableState(),
  sort: 'conversationsCount',
  order: '-',
});

const fetchReportsWithRetry = async () => {
  const params = {
    since: from.value,
    until: to.value,
    businessHours: businessHours.value,
  };
  try {
    await store.dispatch(props.actionKey, params);
  } catch {
    try {
      await store.dispatch(props.actionKey, params);
    } catch {
      useAlert(t('REPORT.SUMMARY_FETCHING_FAILED'));
    }
  }
};

const fetchAllData = () => {
  store.dispatch(props.fetchItemsKey);
  fetchReportsWithRetry();
};

onMounted(() => fetchAllData());

const onFilterChange = updatedFilter => {
  from.value = updatedFilter.from;
  to.value = updatedFilter.to;
  businessHours.value = updatedFilter.businessHours;
  fetchAllData();
};

const downloadReports = (exportFormat = 'csv') => {
  const dispatchMethods = {
    agent: 'downloadAgentReports',
    label: 'downloadLabelReports',
    inbox: 'downloadInboxReports',
    team: 'downloadTeamReports',
  };
  if (dispatchMethods[props.type]) {
    const fileName = generateFileName({
      type: props.type,
      to: to.value,
      businessHours: businessHours.value,
      format: exportFormat,
      accountName: currentAccount.value?.name,
    });
    const params = {
      from: from.value,
      to: to.value,
      fileName,
      businessHours: businessHours.value,
      exportFormat,
    };
    store.dispatch(dispatchMethods[props.type], params);
  }
};

defineExpose({ downloadReports });
</script>

<template>
  <OverviewReportFilters
    :disabled="isLoading"
    @filter-change="onFilterChange"
  />
  <div class="mt-5 flex min-h-0 flex-1 flex-col">
    <ListTable
      v-model:state="state"
      :label="t(`SUMMARY_REPORTS.${type.toUpperCase()}`)"
      :columns="columns"
      :rows="tableData"
      :is-loading="isLoading"
      :search="searchByName"
      :count-label="
        count =>
          t(`SUMMARY_REPORTS.COUNT.${type.toUpperCase()}`, count, { n: count })
      "
    >
      <template #title="{ row }">
        <SummaryReportLink :row="{ original: row }" />
      </template>
      <template #cell-sharePercent="{ row }">
        <span
          class="block whitespace-nowrap tabular-nums"
          :class="shareClass(row)"
        >
          {{ row.sharePercentDisplay }}
        </span>
      </template>
      <template #card-status="{ row }">
        <template v-for="[label, key] in cardMetrics" :key="key">
          <span v-if="shown(row[key]) !== null" class="block truncate">
            {{ t(label) }} {{ row[key] }}
          </span>
        </template>
      </template>
    </ListTable>
  </div>
</template>
