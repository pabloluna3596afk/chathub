<script>
import V4Button from 'dashboard/components-next/button/Button.vue';
import { mapGetters } from 'vuex';
import { useAlert } from 'dashboard/composables';
import SLAMetrics from './components/SLA/SLAMetrics.vue';
import SLATable from './components/SLA/SLATable.vue';
import SLAReportFilters from './components/SLA/SLAReportFilters.vue';
import { generateFileName } from 'dashboard/helper/downloadHelper';
import ReportHeader from './components/ReportHeader.vue';
import SLAPaywallEnterprise from '../sla/SLAPaywallEnterprise.vue';
import Banner from 'dashboard/components-next/banner/Banner.vue';
export default {
  name: 'SLAReports',
  components: {
    V4Button,
    ReportHeader,
    SLAMetrics,
    SLATable,
    SLAReportFilters,
    SLAPaywallEnterprise,
    Banner,
  },
  data() {
    return {
      pageNumber: 1,
      activeFilter: {
        from: 0,
        to: 0,
        assigned_agent_id: null,
        inbox_id: null,
        team_id: null,
        sla_policy_id: null,
        label_list: null,
      },
    };
  },
  computed: {
    ...mapGetters({
      slaReports: 'slaReports/getAll',
      slaMetrics: 'slaReports/getMetrics',
      slaMeta: 'slaReports/getMeta',
      uiFlags: 'slaReports/getUIFlags',
      accountId: 'getCurrentAccountId',
      currentUser: 'getCurrentUser',
      isOnChatwootCloud: 'globalConfig/isOnChatwootCloud',
      isFeatureEnabledonAccount: 'accounts/isFeatureEnabledonAccount',
      getAccount: 'accounts/getAccount',
    }),
    // On a page reload the account arrives after this page is mounted.
    isAccountLoaded() {
      return Boolean(this.getAccount(this.accountId).id);
    },
    isBehindAPaywall() {
      return !this.isFeatureEnabledonAccount(this.accountId, 'sla');
    },
    fetchError() {
      const errors = [this.uiFlags.reportsError, this.uiFlags.metricsError];
      if (errors.includes('access'))
        return this.$t('SLA_REPORTS.ACCESS_DENIED');
      return errors.includes('load')
        ? this.$t('REPORT.DATA_FETCHING_FAILED')
        : '';
    },
  },
  watch: {
    isBehindAPaywall() {
      this.loadPage();
    },
  },
  mounted() {
    this.loadPage();
  },
  methods: {
    loadPage() {
      if (this.isBehindAPaywall) return;
      this.$store.dispatch('agents/get');
      this.$store.dispatch('inboxes/get');
      this.$store.dispatch('teams/get');
      this.$store.dispatch('labels/get');
      this.$store.dispatch('sla/get');
      this.fetchSLAMetrics();
      this.fetchSLAReports();
    },
    fetchSLAReports({ pageNumber } = {}) {
      if (this.isBehindAPaywall) return;
      this.$store.dispatch('slaReports/get', {
        page: pageNumber || this.pageNumber,
        ...this.activeFilter,
      });
    },
    fetchSLAMetrics() {
      if (this.isBehindAPaywall) return;
      this.$store.dispatch('slaReports/getMetrics', this.activeFilter);
    },
    onPageChange(pageNumber) {
      this.fetchSLAReports({ pageNumber });
    },
    onFilterChange(params) {
      this.activeFilter = params;
      this.fetchSLAReports();
      this.fetchSLAMetrics();
    },
    onClickUpgrade() {
      this.$router.push({
        name: 'billing_settings_index',
        params: { accountId: this.accountId },
      });
    },
    downloadReports() {
      const type = 'sla';
      try {
        this.$store.dispatch('slaReports/download', {
          fileName: generateFileName({ type, to: this.activeFilter.to }),
          ...this.activeFilter,
        });
      } catch (error) {
        useAlert(this.$t('SLA_REPORTS.DOWNLOAD_FAILED'));
      }
    },
  },
};
</script>

<template>
  <ReportHeader :header-title="$t('SLA_REPORTS.HEADER')">
    <V4Button
      v-if="!isBehindAPaywall && !fetchError"
      :label="$t('SLA_REPORTS.DOWNLOAD_SLA_REPORTS')"
      icon="i-ph-download-simple"
      size="sm"
      @click="downloadReports"
    />
  </ReportHeader>
  <SLAPaywallEnterprise
    v-if="isBehindAPaywall && isAccountLoaded"
    :is-super-admin="currentUser.type === 'SuperAdmin'"
    :is-on-chatwoot-cloud="isOnChatwootCloud"
    @upgrade="onClickUpgrade"
  />
  <div v-else-if="!isBehindAPaywall" class="flex flex-col flex-1 gap-6">
    <SLAReportFilters @filter-change="onFilterChange" />
    <Banner v-if="fetchError" color="ruby" role="alert">
      {{ fetchError }}
    </Banner>
    <template v-else>
      <SLAMetrics
        :hit-rate="slaMetrics.hitRate"
        :no-of-breaches="slaMetrics.numberOfSLAMisses"
        :no-of-conversations="slaMetrics.numberOfConversations"
        :is-loading="uiFlags.isFetchingMetrics"
      />
      <SLATable
        :sla-reports="slaReports"
        :is-loading="uiFlags.isFetching"
        :current-page="Number(slaMeta.currentPage)"
        :total-count="Number(slaMeta.count)"
        @page-change="onPageChange"
      />
    </template>
  </div>
</template>
