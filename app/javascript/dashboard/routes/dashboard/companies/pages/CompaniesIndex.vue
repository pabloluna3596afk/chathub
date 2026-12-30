<script setup>
import { ref, computed, onMounted, watch } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useUISettings } from 'dashboard/composables/useUISettings';
import { useAlert } from 'dashboard/composables';
import { debounce } from '@chatwoot/utils';
import { initialTableState } from 'dashboard/components-next/compact-table/useListTable';
import { useCompaniesStore } from 'dashboard/stores/companies';
import { parseAPIErrorResponse } from 'dashboard/store/utils/api';
import { useAccount } from 'dashboard/composables/useAccount';
import { FEATURE_FLAGS } from 'dashboard/featureFlags';

import CompaniesListLayout from 'dashboard/components-next/Companies/CompaniesListLayout.vue';
import CompaniesTable from 'dashboard/components-next/Companies/CompaniesTable.vue';
import CompanyCreateDialog from 'dashboard/components-next/Companies/CompanyCreateDialog.vue';
import LoadErrorNotice from 'dashboard/components-next/LoadErrorNotice.vue';

const DEFAULT_SORT_FIELD = 'name';
const DEBOUNCE_DELAY = 300;

const companiesStore = useCompaniesStore();

const route = useRoute();
const router = useRouter();
const { t } = useI18n();
const { currentAccount, isCloudFeatureEnabled } = useAccount();
const companiesEnabled = computed(() =>
  isCloudFeatureEnabled(FEATURE_FLAGS.COMPANIES)
);

const { updateUISettings, uiSettings } = useUISettings();

const companies = computed(() => companiesStore.getCompaniesList);
const meta = computed(() => companiesStore.getMeta);
const uiFlags = computed(() => companiesStore.getUIFlags);

const createCompanyDialogRef = ref(null);
const loadError = ref('');
const hasLoadError = ref(false);
const hasLoaded = ref(false);

const parseSortSettings = (sortString = '') => {
  const hasDescending = sortString.startsWith('-');
  const sortField = hasDescending ? sortString.slice(1) : sortString;
  return {
    sort: sortField || DEFAULT_SORT_FIELD,
    order: hasDescending ? '-' : '',
  };
};

const { companies_sort_by: companySortBy = DEFAULT_SORT_FIELD } =
  uiSettings.value ?? {};
const { sort: initialSort, order: initialOrder } = parseSortSettings(
  route.query.sort || companySortBy
);

const tableState = ref({
  ...initialTableState(),
  query: route.query.search || '',
  page: Number(route.query.page) || 1,
  sort: initialSort,
  order: initialOrder,
});

const isFetchingList = computed(() => uiFlags.value.fetchingList);
const isCreatingCompany = computed(() => uiFlags.value.creatingItem);

const updateURLParams = () => {
  const { page, query: search, sort, order } = tableState.value;
  const query = { ...route.query, page: String(page), sort: `${order}${sort}` };
  if (search) query.search = search;
  else delete query.search;
  router.replace({ query });
};

const fetchCompanies = async () => {
  if (!companiesEnabled.value) return;
  const { page, query: search, sort, order } = tableState.value;
  try {
    if (search)
      await companiesStore.search({ search, page, sort: `${order}${sort}` });
    else await companiesStore.get({ page, sort: `${order}${sort}` });
    hasLoaded.value = true;
    loadError.value = '';
    hasLoadError.value = false;
  } catch (error) {
    loadError.value = parseAPIErrorResponse(error);
    hasLoadError.value = true;
  }
};
const searchCompanies = debounce(fetchCompanies, DEBOUNCE_DELAY);
watch(tableState, (value, previous) => {
  updateURLParams();
  if (value.sort !== previous.sort || value.order !== previous.order) {
    updateUISettings({ companies_sort_by: `${value.order}${value.sort}` });
  }
  if (value.query !== previous.query) searchCompanies();
  else fetchCompanies();
});

const showCompany = companyId => {
  router.push({
    name: 'companies_dashboard_show',
    params: {
      accountId: route.params.accountId,
      companyId,
    },
  });
};

const openCreateCompanyDialog = () => {
  createCompanyDialogRef.value?.open();
};

const createCompany = async company => {
  try {
    const newCompany = await companiesStore.create(company);
    createCompanyDialogRef.value?.onSuccess();
    useAlert(t('COMPANIES.CREATE.MESSAGES.SUCCESS'));
    showCompany(newCompany.id);
  } catch {
    useAlert(t('COMPANIES.CREATE.MESSAGES.ERROR'));
  }
};

watch(companiesEnabled, fetchCompanies);
onMounted(fetchCompanies);
</script>

<template>
  <div
    v-if="currentAccount?.id && !companiesEnabled"
    class="flex flex-col gap-2 p-8"
  >
    <h1 class="text-heading-2 text-n-slate-12">{{ t('COMPANIES.HEADER') }}</h1>
    <p class="text-n-slate-11">{{ t('COMPANIES.DISABLED') }}</p>
  </div>
  <CompaniesListLayout
    v-else-if="companiesEnabled"
    :header-title="t('COMPANIES.HEADER')"
    @create="openCreateCompanyDialog"
  >
    <div
      data-testid="companies-content"
      class="flex min-h-0 flex-1 flex-col"
      :aria-busy="isFetchingList"
    >
      <LoadErrorNotice
        v-if="hasLoadError"
        :compact="hasLoaded"
        :title="t('COMPANIES.LOAD_ERROR')"
        :message="loadError"
        :retry-label="t('INTERNAL_TASKS.KANBAN.RETRY')"
        :retrying="isFetchingList"
        @retry="fetchCompanies"
      />
      <CompaniesTable
        v-if="!hasLoadError || hasLoaded"
        v-model:state="tableState"
        :companies="companies"
        :total="Number(meta.totalCount || 0)"
        :unfiltered-total="meta.unfilteredCount"
        :is-loading="isFetchingList && !hasLoaded"
        :is-updating="isFetchingList && hasLoaded"
        @show-company="showCompany"
      />
    </div>
    <CompanyCreateDialog
      ref="createCompanyDialogRef"
      :is-loading="isCreatingCompany"
      @create="createCompany"
    />
  </CompaniesListLayout>
</template>
