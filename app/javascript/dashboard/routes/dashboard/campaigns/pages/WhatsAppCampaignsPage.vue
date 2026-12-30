<script setup>
import { computed, onActivated, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import {
  useStore,
  useStoreGetters,
  useMapGetter,
} from 'dashboard/composables/store';
import ListNoResults from 'dashboard/components-next/list-toolbar/ListNoResults.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import CampaignLayout from 'dashboard/components-next/Campaigns/CampaignLayout.vue';
import WhatsAppCampaignsTable from 'dashboard/components-next/Campaigns/Pages/CampaignPage/WhatsAppCampaign/WhatsAppCampaignsTable.vue';
import WhatsAppCampaignsFilterBar from 'dashboard/components-next/Campaigns/Pages/CampaignPage/WhatsAppCampaign/WhatsAppCampaignsFilterBar.vue';
import ConfirmDeleteCampaignDialog from 'dashboard/components-next/Campaigns/Pages/CampaignPage/ConfirmDeleteCampaignDialog.vue';
import WhatsAppCampaignEmptyState from 'dashboard/components-next/Campaigns/EmptyState/WhatsAppCampaignEmptyState.vue';
import PaginationFooter from 'dashboard/components-next/pagination/PaginationFooter.vue';
import { useRouter } from 'vue-router';
import { includesText } from 'shared/helpers/textSearch';

const DEFAULT_ITEMS_PER_PAGE = 25;
const PER_PAGE_OPTIONS = [15, 25, 50, 100];

const { t } = useI18n();
const getters = useStoreGetters();
const store = useStore();
const router = useRouter();
const activeSort = computed(() => store.state.campaigns.sort.replace(/^-/, ''));
const activeOrdering = computed(() =>
  store.state.campaigns.sort.startsWith('-') ? '-' : ''
);

const sortVisible = ref(false);
const hasHiddenSort = ref(false);
const totalCount = computed(() => store.state.campaigns.whatsAppTotal);
const selectedCampaign = ref(null);
const currentPage = ref(1);
const itemsPerPage = ref(DEFAULT_ITEMS_PER_PAGE);
const searchQuery = ref('');
const statusFilter = computed({
  get: () => store.state.campaigns.whatsAppFilters.statuses,
  set: statuses =>
    store.commit('campaigns/setWhatsAppFilters', {
      ...store.state.campaigns.whatsAppFilters,
      statuses,
    }),
});
const inboxIds = computed({
  get: () => store.state.campaigns.whatsAppFilters.inboxIds,
  set: ids =>
    store.commit('campaigns/setWhatsAppFilters', {
      ...store.state.campaigns.whatsAppFilters,
      inboxIds: ids,
    }),
});
const hasFilters = computed(
  () => statusFilter.value.length > 0 || inboxIds.value.length > 0
);
const fetchCampaigns = sort =>
  store.dispatch('campaigns/get', {
    sort: sort || store.state.campaigns.sort,
    statuses: statusFilter.value,
    inboxIds: inboxIds.value,
  });
const handleSort = ({ sort, order }) => {
  currentPage.value = 1;
  fetchCampaigns(`${order}${sort}`);
};

const uiFlags = useMapGetter('campaigns/getUIFlags');
onActivated(() => fetchCampaigns());
watch([statusFilter, inboxIds], () => fetchCampaigns());
const isFetchingCampaigns = computed(() => uiFlags.value.isFetching);
const confirmDeleteCampaignDialogRef = ref(null);

const WhatsAppCampaigns = computed(
  () => getters['campaigns/getWhatsAppCampaigns'].value
);

const whatsappInboxes = useMapGetter('inboxes/getWhatsAppInboxes');

const sortedCampaigns = WhatsAppCampaigns;

const filteredCampaigns = computed(() => {
  const query = searchQuery.value.trim();

  return sortedCampaigns.value.filter(campaign => {
    return includesText(campaign.title, query);
  });
});

const paginatedCampaigns = computed(() => {
  const start = (currentPage.value - 1) * itemsPerPage.value;
  return filteredCampaigns.value.slice(start, start + itemsPerPage.value);
});
watch(
  () => filteredCampaigns.value.length,
  count => {
    currentPage.value = Math.min(
      currentPage.value,
      Math.max(1, Math.ceil(count / itemsPerPage.value))
    );
  }
);

const hasNoWhatsAppCampaigns = computed(
  () =>
    WhatsAppCampaigns.value?.length === 0 &&
    !hasFilters.value &&
    !isFetchingCampaigns.value
);

const showFilteredEmpty = computed(
  () =>
    !isFetchingCampaigns.value &&
    (WhatsAppCampaigns.value?.length > 0 || hasFilters.value) &&
    filteredCampaigns.value.length === 0
);

watch([searchQuery, statusFilter, inboxIds, itemsPerPage], () => {
  currentPage.value = 1;
});

const openCreateDialog = () => router.push({ name: 'campaigns_whatsapp_new' });

const handleEdit = campaign =>
  router.push({
    name: 'campaigns_whatsapp_edit',
    params: { campaignId: campaign.id },
  });

const handleDelete = campaign => {
  selectedCampaign.value = campaign;
  confirmDeleteCampaignDialogRef.value.dialogRef.open();
};

const goToAnalytics = campaign => {
  router.push({
    name: 'campaigns_whatsapp_analytics',
    params: { campaignId: campaign.id },
  });
};

const handleShowDetail = campaign =>
  ['draft', 'active'].includes(campaign.campaign_status)
    ? handleEdit(campaign)
    : goToAnalytics(campaign);

const handlePageChange = page => {
  currentPage.value = page;
};

const clearFilters = () => {
  searchQuery.value = '';
  store.commit('campaigns/setWhatsAppFilters', { statuses: [], inboxIds: [] });
};
</script>

<template>
  <CampaignLayout
    full-width
    compact-action
    :header-title="t('CAMPAIGN.WHATSAPP.HEADER_TITLE')"
    :button-label="t('CAMPAIGN.WHATSAPP.NEW_CAMPAIGN')"
    @click="openCreateDialog"
  >
    <div
      v-if="isFetchingCampaigns && !WhatsAppCampaigns.length && !hasFilters"
      class="flex items-center justify-center py-10 text-n-slate-11"
    >
      <Spinner />
    </div>

    <template v-else-if="!hasNoWhatsAppCampaigns">
      <div class="flex flex-1 flex-col gap-4">
        <WhatsAppCampaignsFilterBar
          v-model:search-query="searchQuery"
          v-model:status-filter="statusFilter"
          v-model:inbox-ids="inboxIds"
          :total-count="totalCount"
          :show-sort="hasHiddenSort || showFilteredEmpty"
          :inboxes="whatsappInboxes"
          :filtered-count="filteredCampaigns.length"
          :sort-visible="sortVisible && !showFilteredEmpty"
          :active-sort="activeSort"
          :active-ordering="activeOrdering"
          @clear-filters="clearFilters"
          @update:sort="handleSort"
        />

        <ListNoResults
          v-if="showFilteredEmpty"
          :query="searchQuery"
          :has-filters="hasFilters"
          @clear="clearFilters"
        />
        <WhatsAppCampaignsTable
          v-else
          :show-inbox="whatsappInboxes.length > 1"
          :campaigns="paginatedCampaigns"
          :is-updating="isFetchingCampaigns"
          :active-sort="activeSort"
          :active-ordering="activeOrdering"
          @update:sort="handleSort"
          @sort-visibility-change="sortVisible = $event"
          @hidden-sort-change="hasHiddenSort = $event"
          @show-detail="handleShowDetail"
          @edit="handleEdit"
          @delete="handleDelete"
          @analytics="goToAnalytics"
        />

        <footer class="sticky bottom-0 z-10 mt-auto bg-n-surface-1">
          <PaginationFooter
            :current-page="currentPage"
            :total-items="filteredCampaigns.length"
            :total-label="
              t('CAMPAIGN.WHATSAPP.LIST.COUNT', filteredCampaigns.length, {
                count: filteredCampaigns.length,
              })
            "
            :items-per-page="itemsPerPage"
            :per-page-options="PER_PAGE_OPTIONS"
            hide-edge-navigation-on-mobile
            current-page-info="CAMPAIGN.WHATSAPP.LIST.PAGE_INFO"
            class="before:hidden"
            @update:current-page="handlePageChange"
            @update:items-per-page="itemsPerPage = $event"
          />
        </footer>
      </div>
    </template>

    <WhatsAppCampaignEmptyState
      v-else
      :title="t('CAMPAIGN.WHATSAPP.EMPTY_STATE.TITLE')"
      :subtitle="t('CAMPAIGN.WHATSAPP.EMPTY_STATE.SUBTITLE')"
      class="pt-14"
    />

    <ConfirmDeleteCampaignDialog
      ref="confirmDeleteCampaignDialogRef"
      :selected-campaign="selectedCampaign"
    />
  </CampaignLayout>
</template>
