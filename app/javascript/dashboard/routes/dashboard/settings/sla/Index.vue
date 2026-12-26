<script>
import AddSLA from './AddSLA.vue';
import SettingsLayout from '../SettingsLayout.vue';
import BaseSettingsHeader from 'dashboard/routes/dashboard/settings/components/BaseSettingsHeader.vue';
import SettingsHeaderAction from 'dashboard/routes/dashboard/settings/components/SettingsHeaderAction.vue';
import ListNoResults from 'dashboard/components-next/list-toolbar/ListNoResults.vue';
import SLAPaywallEnterprise from './SLAPaywallEnterprise.vue';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';
import ListCard from 'dashboard/components-next/ListCard/ListCard.vue';
import InfoChip from 'dashboard/components-next/ListCard/InfoChip.vue';

import { mapGetters } from 'vuex';
import { convertSecondsToTimeUnit } from '@chatwoot/utils';
import { useAlert } from 'dashboard/composables';
import { picoSearch } from '@chatwoot/pico-search';

export default {
  components: {
    AddSLA,
    SettingsLayout,
    BaseSettingsHeader,
    SLAPaywallEnterprise,
    CompactTable,
    ListNoResults,
    SettingsHeaderAction,
    ListCard,
    InfoChip,
  },
  data() {
    return {
      loading: {},
      showAddPopup: false,
      showDeleteConfirmationPopup: false,
      selectedResponse: {},
      searchQuery: '',
    };
  },
  computed: {
    ...mapGetters({
      isOnChatwootCloud: 'globalConfig/isOnChatwootCloud',
      isFeatureEnabledonAccount: 'accounts/isFeatureEnabledonAccount',
      records: 'sla/getSLA',
      currentUser: 'getCurrentUser',
      accountId: 'getCurrentAccountId',
      uiFlags: 'sla/getUIFlags',
    }),
    deleteConfirmText() {
      return this.$t('SLA.DELETE.CONFIRM.YES');
    },
    deleteRejectText() {
      return this.$t('SLA.DELETE.CONFIRM.NO');
    },
    deleteMessage() {
      return ` ${this.selectedResponse.name}`;
    },
    isBehindAPaywall() {
      return !this.isFeatureEnabledonAccount(this.accountId, 'sla');
    },
    isSuperAdmin() {
      return this.currentUser.type === 'SuperAdmin';
    },
    columns() {
      return [
        { key: 'name', label: this.$t('SLA.LIST.TABLE_HEADER.SLA') },
        {
          key: 'business_hours',
          label: this.$t('SLA.LIST.TABLE_HEADER.BUSINESS_HOURS'),
          value: row =>
            this.$t(
              row.only_during_business_hours
                ? 'SLA.LIST.BUSINESS_HOURS_ON'
                : 'SLA.LIST.BUSINESS_HOURS_OFF'
            ),
        },
        ...[
          ['first_response_time_threshold', 'FIRST_RESPONSE'],
          ['next_response_time_threshold', 'NEXT_RESPONSE'],
          ['resolution_time_threshold', 'RESOLUTION'],
        ].map(([key, label]) => ({
          key,
          label: this.$t(`SLA.LIST.TABLE_HEADER.${label}`),
          value: row => this.displayTime(row[key]),
          class: 'w-40',
        })),
      ];
    },
    filteredRecords() {
      const query = this.searchQuery.trim();
      if (!query) return this.records;
      return picoSearch(this.records, query, ['name', 'description']);
    },
  },
  mounted() {
    this.$store.dispatch('sla/get');
  },
  methods: {
    openAddPopup() {
      if (this.isBehindAPaywall) {
        return;
      }
      this.showAddPopup = true;
    },
    hideAddPopup() {
      this.showAddPopup = false;
    },
    openDeletePopup(response) {
      this.showDeleteConfirmationPopup = true;
      this.selectedResponse = response;
    },
    getSlaMenuItems(sla) {
      return [
        {
          action: 'delete',
          label: this.$t('SLA.FORM.DELETE'),
          icon: 'i-lucide-trash',
          disabled: !!this.loading[sla.id],
        },
      ];
    },
    closeDeletePopup() {
      this.showDeleteConfirmationPopup = false;
    },
    confirmDeletion() {
      this.loading[this.selectedResponse.id] = true;
      this.closeDeletePopup();
      this.deleteSla(this.selectedResponse.id);
    },
    deleteSla(id) {
      this.$store
        .dispatch('sla/delete', id)
        .then(() => {
          useAlert(this.$t('SLA.DELETE.API.SUCCESS_MESSAGE'));
        })
        .catch(() => {
          useAlert(this.$t('SLA.DELETE.API.ERROR_MESSAGE'));
        })
        .finally(() => {
          this.loading[this.selectedResponse.id] = false;
        });
    },
    displayTime(threshold) {
      if (threshold === null || threshold === undefined || threshold === '') {
        return '—';
      }
      const { time, unit } = convertSecondsToTimeUnit(threshold, {
        minute: 'm',
        hour: 'h',
        day: 'd',
      });
      if (!time) return '-';
      return `${time}${unit}`;
    },
    handleSlaAction(sla, { action }) {
      if (action === 'delete') this.openDeletePopup(sla);
    },
    onClickCTA() {
      this.$router.push({
        name: 'billing_settings_index',
        params: { accountId: this.accountId },
      });
    },
  },
};
</script>

<template>
  <SettingsLayout
    :is-loading="uiFlags.isFetching"
    :loading-message="$t('SLA.LOADING')"
  >
    <template #header>
      <BaseSettingsHeader
        v-model:search-query="searchQuery"
        :title="$t('SLA.HEADER')"
        :description="$t('SLA.DESCRIPTION')"
        :link-text="$t('SLA.LEARN_MORE')"
        :search-placeholder="
          isBehindAPaywall ? '' : $t('SLA.SEARCH_PLACEHOLDER')
        "
        :count="filteredRecords.length"
        :total-label="
          !isBehindAPaywall && records.length
            ? $t('SLA.COUNT', { n: records.length })
            : ''
        "
        feature-name="sla"
      >
        <template v-if="!isBehindAPaywall" #actions>
          <SettingsHeaderAction
            :label="$t('SLA.ADD_ACTION')"
            @click="openAddPopup"
          />
        </template>
      </BaseSettingsHeader>
    </template>
    <template #body>
      <SLAPaywallEnterprise
        v-if="isBehindAPaywall"
        :is-super-admin="isSuperAdmin"
        :is-on-chatwoot-cloud="isOnChatwootCloud"
        @upgrade="onClickCTA"
      />
      <ListNoResults
        v-else-if="records.length && !filteredRecords.length"
        :query="searchQuery"
        @clear="searchQuery = ''"
      />
      <div v-else class="min-w-0">
        <p
          v-if="!records.length"
          class="py-20 text-center text-body-main text-n-slate-11 md:hidden"
        >
          {{ $t('SLA.LIST.404') }}
        </p>
        <div class="flex min-w-0 flex-col gap-3 md:hidden">
          <ListCard
            v-for="sla in filteredRecords"
            :key="sla.id"
            :title="sla.name"
            :subtitle="sla.description"
            :menu-items="getSlaMenuItems(sla)"
            @action="handleSlaAction(sla, $event)"
          >
            <template #chips>
              <InfoChip
                :tone="sla.only_during_business_hours ? 'success' : 'neutral'"
                class="gap-1"
              >
                <span>{{ $t('SLA.LIST.TABLE_HEADER.BUSINESS_HOURS') }}</span>
                {{
                  sla.only_during_business_hours
                    ? $t('SLA.LIST.BUSINESS_HOURS_ON')
                    : $t('SLA.LIST.BUSINESS_HOURS_OFF')
                }}
              </InfoChip>
              <InfoChip class="gap-1">
                <span>{{ $t('SLA.FORM.FIRST_RESPONSE_TIME.LABEL') }}</span>
                <span>
                  {{ displayTime(sla.first_response_time_threshold) }}
                </span>
              </InfoChip>
              <InfoChip class="gap-1">
                <span>{{ $t('SLA.FORM.NEXT_RESPONSE_TIME.LABEL') }}</span>
                <span>{{ displayTime(sla.next_response_time_threshold) }}</span>
              </InfoChip>
              <InfoChip class="gap-1">
                <span>{{ $t('SLA.FORM.RESOLUTION_TIME.LABEL') }}</span>
                <span>{{ displayTime(sla.resolution_time_threshold) }}</span>
              </InfoChip>
            </template>
          </ListCard>
        </div>
        <CompactTable
          class="hidden md:block"
          :label="$t('SLA.HEADER')"
          :columns="columns"
          :rows="filteredRecords"
          :row-actions="getSlaMenuItems"
          :empty-message="$t('SLA.LIST.404')"
          @action="({ row }) => openDeletePopup(row)"
        >
          <template #title-note="{ row }">
            <span class="truncate text-n-slate-11">{{ row.description }}</span>
          </template>
        </CompactTable>
      </div>

      <woot-modal v-model:show="showAddPopup" :on-close="hideAddPopup">
        <AddSLA @close="hideAddPopup" />
      </woot-modal>

      <woot-delete-modal
        v-model:show="showDeleteConfirmationPopup"
        :on-close="closeDeletePopup"
        :on-confirm="confirmDeletion"
        :title="$t('SLA.DELETE.CONFIRM.TITLE')"
        :message="$t('SLA.DELETE.CONFIRM.MESSAGE')"
        :message-value="deleteMessage"
        :confirm-text="deleteConfirmText"
        :reject-text="deleteRejectText"
      />
    </template>
  </SettingsLayout>
</template>
