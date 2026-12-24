<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore } from 'dashboard/composables/store';
import { useAccount } from 'dashboard/composables/useAccount';
import { FEATURE_FLAGS } from 'dashboard/featureFlags';
import V4Button from 'dashboard/components-next/button/Button.vue';
import { useAlert, useTrack } from 'dashboard/composables';
import ReportFilters from './components/ReportFilters.vue';
import { GROUP_BY_FILTER } from './constants';
import { REPORTS_EVENTS } from '../../../../helper/AnalyticsHelper/events';
import { generateFileName } from 'dashboard/helper/downloadHelper';
import ReportContainer from './ReportContainer.vue';
import ReportHeader from './components/ReportHeader.vue';

const REPORTS_KEYS = {
  CONVERSATIONS: 'conversations_count',
  INCOMING_MESSAGES: 'incoming_messages_count',
  OUTGOING_MESSAGES: 'outgoing_messages_count',
  FIRST_RESPONSE_TIME: 'avg_first_response_time',
  RESOLUTION_TIME: 'avg_resolution_time',
  RESOLUTION_COUNT: 'resolutions_count',
  REPLY_TIME: 'reply_time',
};

const { t } = useI18n();
const store = useStore();
const { currentAccount, isCloudFeatureEnabled } = useAccount();
const canDownloadReports = computed(() =>
  isCloudFeatureEnabled(FEATURE_FLAGS.REPORT_EXPORT)
);
const from = ref(0);
const to = ref(0);
const groupBy = ref(GROUP_BY_FILTER[1]);
const businessHours = ref(false);

const getRequestPayload = () => ({
  from: from.value,
  to: to.value,
  groupBy: groupBy.value?.period,
  businessHours: businessHours.value,
});
const fetchAccountSummary = () => {
  try {
    store.dispatch('fetchAccountSummary', getRequestPayload());
  } catch {
    useAlert(t('REPORT.SUMMARY_FETCHING_FAILED'));
  }
};
const fetchChartData = () => {
  [
    'CONVERSATIONS',
    'INCOMING_MESSAGES',
    'OUTGOING_MESSAGES',
    'FIRST_RESPONSE_TIME',
    'RESOLUTION_TIME',
    'RESOLUTION_COUNT',
    'REPLY_TIME',
  ].forEach(async key => {
    try {
      await store.dispatch('fetchAccountReport', {
        metric: REPORTS_KEYS[key],
        ...getRequestPayload(),
      });
    } catch {
      useAlert(t('REPORT.DATA_FETCHING_FAILED'));
    }
  });
};
const downloadConversationReports = async () => {
  const fileName = generateFileName({
    type: 'conversation',
    to: to.value,
    businessHours: businessHours.value,
  });
  try {
    await store.dispatch('downloadConversationsSummaryReports', {
      from: from.value,
      to: to.value,
      fileName,
      businessHours: businessHours.value,
    });
  } catch (error) {
    useAlert(error.response?.data?.error || t('REPORT.DOWNLOAD_FAILED'));
  }
};
const onFilterChange = filters => {
  from.value = filters.from;
  to.value = filters.to;
  groupBy.value = filters.groupBy;
  businessHours.value = filters.businessHours;
  fetchAccountSummary();
  fetchChartData();
  useTrack(REPORTS_EVENTS.FILTER_REPORT, {
    filterValue: {
      from: from.value,
      to: to.value,
      groupBy: groupBy.value,
      businessHours: businessHours.value,
    },
    reportType: 'conversations',
  });
};
</script>

<template>
  <ReportHeader :header-title="$t('REPORT.HEADER')">
    <V4Button
      v-if="canDownloadReports"
      :label="$t('REPORT.DOWNLOAD_CONVERSATION_REPORTS')"
      icon="i-ph-download-simple"
      size="sm"
      @click="downloadConversationReports"
    />
    <p v-else-if="currentAccount?.id" class="m-0 text-sm text-n-slate-11">
      {{ $t('REPORT.DOWNLOAD_UNAVAILABLE') }}
    </p>
  </ReportHeader>
  <div class="flex flex-col">
    <ReportFilters
      :show-entity-filter="false"
      show-group-by
      @filter-change="onFilterChange"
    />
    <ReportContainer
      :group-by="groupBy"
      :from="from"
      :to="to"
      :business-hours="businessHours"
    />
  </div>
</template>
