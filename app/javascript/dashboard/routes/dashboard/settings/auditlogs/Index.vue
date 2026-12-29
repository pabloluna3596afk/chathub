<script setup>
import { computed, onMounted, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute, useRouter } from 'vue-router';
import { useDebounceFn } from '@vueuse/core';
import { useAlert } from 'dashboard/composables';
import { useStoreGetters, useStore } from 'dashboard/composables/store';
import { useExactTimestamp } from 'shared/composables/useExactTimestamp';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';
import ListNoResults from 'dashboard/components-next/list-toolbar/ListNoResults.vue';
import { isNarrowing } from 'dashboard/components-next/list-toolbar/filterState';
import PaginationFooter from 'dashboard/components-next/pagination/PaginationFooter.vue';
import BaseSettingsHeader from '../components/BaseSettingsHeader.vue';
import SettingsLayout from '../SettingsLayout.vue';
import AuditLogRangePicker from './components/AuditLogRangePicker.vue';
import {
  auditFilterQuery,
  dateWindowQuery,
  useAuditLogFilters,
} from './useAuditLogFilters';
import { DATE_RANGE_TYPES } from 'dashboard/components/ui/DatePicker/helpers/DatePickerHelper';
import {
  generateTranslationPayload,
  generateLogActionKey,
  auditLogFiltersFromQuery,
  buildAuditLogRouteQuery,
} from 'dashboard/helper/auditlogHelper';
import { FEATURE_FLAGS } from 'dashboard/featureFlags';

const SEARCH_DEBOUNCE_DELAY = 500;
const MIN_SEARCH_LENGTH = 3;

const getters = useStoreGetters();
const store = useStore();
const route = useRoute();
const router = useRouter();
const { t } = useI18n();
const exactTimestamp = useExactTimestamp();

const records = computed(() => getters['auditlogs/getAuditLogs'].value);
const uiFlags = computed(() => getters['auditlogs/getUIFlags'].value);
const meta = computed(() => getters['auditlogs/getMeta'].value);
const agentList = computed(() => getters['agents/getAgents'].value);

const searchQuery = ref(route.query.q ?? '');
// The search term this page last put in the URL. Echoes of our own navigation
// must not overwrite a term the admin is still typing.
const pushedSearch = ref(searchQuery.value);

const filters = computed(() => auditLogFiltersFromQuery(route.query));

const toolbarFilters = useAuditLogFilters(
  filters,
  computed(() => route.query.range)
);
const hasFilters = computed(() => toolbarFilters.value.some(isNarrowing));
const hasActiveFilters = computed(
  () => hasFilters.value || Boolean(filters.value.q)
);
const showRangePicker = ref(false);

const fetchAuditLogs = async () => {
  try {
    await store.dispatch('auditlogs/fetch', filters.value);
  } catch (error) {
    const errorMessage = error?.message || t('AUDIT_LOGS.API.ERROR_MESSAGE');
    useAlert(errorMessage);
  }
};

const updateQuery = partial => {
  // a debounced search can land after the admin has moved to another page
  if (route.name !== 'auditlogs_list') return;
  router.push({
    name: 'auditlogs_list',
    query: buildAuditLogRouteQuery({ ...route.query, ...partial }),
  });
};

const onFiltersUpdate = partial => {
  updateQuery({ ...partial, page: undefined });
};

const onPageChange = page => {
  updateQuery({ page });
};

const onFilterChange = (key, value) => {
  if (key === 'range' && value === DATE_RANGE_TYPES.CUSTOM_RANGE) {
    showRangePicker.value = true;
    return;
  }
  onFiltersUpdate(auditFilterQuery(key, value));
};

const applyCustomRange = ([start, end, range]) => {
  showRangePicker.value = false;
  onFiltersUpdate(dateWindowQuery(start, end, range));
};

const clearFilters = () => {
  pushedSearch.value = '';
  searchQuery.value = '';
  const { sort } = route.query;
  router.push({
    name: 'auditlogs_list',
    query: buildAuditLogRouteQuery({ sort }),
  });
};

const generateLogText = auditLogItem => {
  const payload = generateTranslationPayload(auditLogItem, agentList.value);
  const translationKey = generateLogActionKey(auditLogItem);

  const joinIfArray = value => {
    return Array.isArray(value) ? value.join(', ') : value;
  };

  const mergedPayload = {
    ...payload,
    attributes: joinIfArray(payload.attributes),
    values: joinIfArray(payload.values),
  };
  return t(translationKey, mergedPayload);
};

const showsRawIpAddress = computed(() =>
  getters['accounts/isFeatureEnabledonAccount'].value(
    getters.getCurrentAccountId.value,
    FEATURE_FLAGS.AUDIT_LOG_IP_ADDRESS
  )
);

const commitSearch = useDebounceFn(() => {
  const typed = searchQuery.value.trim();
  const term = typed.length < MIN_SEARCH_LENGTH ? '' : typed;
  if (term === pushedSearch.value) return;
  pushedSearch.value = term;
  onFiltersUpdate({ q: term || undefined });
}, SEARCH_DEBOUNCE_DELAY);

watch(searchQuery, () => commitSearch());

watch(
  () => route.query.q,
  value => {
    const next = value ?? '';
    if (next === pushedSearch.value) return;
    pushedSearch.value = next;
    searchQuery.value = next;
  }
);

watch(
  () => route.query,
  () => {
    if (route.name === 'auditlogs_list') fetchAuditLogs();
  }
);

onMounted(() => {
  store.dispatch('agents/get');
  fetchAuditLogs();
});
const columns = computed(() => [
  {
    key: 'activity',
    label: t('AUDIT_LOGS.LIST.TABLE_HEADER.ACTIVITY'),
    value: generateLogText,
  },
  {
    key: 'created_at',
    label: t('AUDIT_LOGS.LIST.TABLE_HEADER.TIME'),
    class: 'w-52',
    value: row => exactTimestamp(row.created_at),
  },
  {
    key: 'location',
    label: t(
      showsRawIpAddress.value
        ? 'AUDIT_LOGS.LIST.TABLE_HEADER.IP_ADDRESS'
        : 'AUDIT_LOGS.LIST.TABLE_HEADER.LOCATION'
    ),
    class: 'w-36',
    value: row => row.location || row.remote_address,
  },
]);
</script>

<template>
  <SettingsLayout
    :is-loading="uiFlags.fetchingList"
    :loading-message="$t('AUDIT_LOGS.LOADING')"
    :no-records-found="!records.length && !hasActiveFilters"
    :no-records-message="$t('AUDIT_LOGS.LIST.404')"
  >
    <template #header>
      <BaseSettingsHeader
        v-model:search-query="searchQuery"
        has-footer
        :count="meta.totalEntries"
        :total-count="meta.unfilteredTotal"
        :title="$t('AUDIT_LOGS.HEADER')"
        :description="$t('AUDIT_LOGS.DESCRIPTION')"
        :link-text="$t('AUDIT_LOGS.LEARN_MORE')"
        :search-placeholder="$t('AUDIT_LOGS.FILTERS.SEARCH_PLACEHOLDER')"
        :filters="toolbarFilters"
        :total-label="
          meta.totalEntries
            ? $t('AUDIT_LOGS.COUNT', { n: meta.totalEntries })
            : ''
        "
        feature-name="audit_logs"
        @filter-change="onFilterChange"
        @clear="clearFilters"
      >
        <template v-if="showRangePicker" #filterExtra>
          <AuditLogRangePicker
            :since="filters.since"
            :until="filters.until"
            @apply="applyCustomRange"
            @close="showRangePicker = false"
          />
        </template>
      </BaseSettingsHeader>
    </template>
    <template #loading>
      <CompactTable
        is-loading
        :label="$t('AUDIT_LOGS.HEADER')"
        :columns="columns"
      />
    </template>
    <template #body>
      <ListNoResults
        v-if="!records.length"
        :query="filters.q"
        :has-filters="hasFilters"
        @clear="clearFilters"
      />
      <div v-else class="flex flex-col">
        <CompactTable
          :label="$t('AUDIT_LOGS.HEADER')"
          :columns="columns"
          :rows="records"
        >
          <template #title="{ row }">{{ generateLogText(row) }}</template>
          <template #meta="{ row }">
            {{ exactTimestamp(row.created_at) }}
            &middot; {{ row.location || row.remote_address }}
          </template>
        </CompactTable>
        <PaginationFooter
          :current-page="Number(meta.currentPage)"
          :total-items="meta.totalEntries"
          :items-per-page="meta.perPage"
          class="!px-0"
          @update:current-page="onPageChange"
        />
      </div>
    </template>
  </SettingsLayout>
</template>
