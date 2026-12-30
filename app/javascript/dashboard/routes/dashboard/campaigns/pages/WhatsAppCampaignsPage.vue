<script setup>
import { computed, onActivated, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute, useRouter } from 'vue-router';
import { useSessionStorage } from '@vueuse/core';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { initialTableState } from 'dashboard/components-next/compact-table/useListTable';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import CampaignLayout from 'dashboard/components-next/Campaigns/CampaignLayout.vue';
import WhatsAppCampaignsTable from 'dashboard/components-next/Campaigns/Pages/CampaignPage/WhatsAppCampaign/WhatsAppCampaignsTable.vue';
import ConfirmDeleteCampaignDialog from 'dashboard/components-next/Campaigns/Pages/CampaignPage/ConfirmDeleteCampaignDialog.vue';
import WhatsAppCampaignEmptyState from 'dashboard/components-next/Campaigns/EmptyState/WhatsAppCampaignEmptyState.vue';

const { t } = useI18n();
const store = useStore();
const route = useRoute();
const router = useRouter();
const savedSort = store.state.campaigns.sort;
const tableState = useSessionStorage(`whatsapp-campaigns-table:${route.path}`, {
  ...initialTableState(),
  sort: savedSort.replace(/^-/, ''),
  order: savedSort.startsWith('-') ? '-' : '',
});
const campaigns = useMapGetter('campaigns/getWhatsAppCampaigns');
const whatsappInboxes = useMapGetter('inboxes/getWhatsAppInboxes');
const uiFlags = useMapGetter('campaigns/getUIFlags');
const isFetching = computed(() => uiFlags.value.isFetching);
const selectedCampaign = ref(null);
const confirmDeleteCampaignDialogRef = ref(null);

const fetchCampaigns = () =>
  store.dispatch('campaigns/get', {
    sort: `${tableState.value.order}${tableState.value.sort}`,
  });
onActivated(fetchCampaigns);
watch(
  [() => tableState.value.sort, () => tableState.value.order],
  fetchCampaigns
);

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
const goToAnalytics = campaign =>
  router.push({
    name: 'campaigns_whatsapp_analytics',
    params: { campaignId: campaign.id },
  });
const handleShowDetail = campaign =>
  ['draft', 'active'].includes(campaign.campaign_status)
    ? handleEdit(campaign)
    : goToAnalytics(campaign);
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
      v-if="isFetching && !campaigns.length"
      class="flex items-center justify-center py-10 text-n-slate-11"
    >
      <Spinner />
    </div>
    <WhatsAppCampaignsTable
      v-else-if="campaigns.length"
      v-model:state="tableState"
      :show-inbox="whatsappInboxes.length > 1"
      :inboxes="whatsappInboxes"
      :campaigns="campaigns"
      :is-updating="isFetching"
      @show-detail="handleShowDetail"
      @edit="handleEdit"
      @delete="handleDelete"
      @analytics="goToAnalytics"
    />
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
