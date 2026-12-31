<script setup>
import {
  computed,
  onActivated,
  onBeforeUnmount,
  onDeactivated,
  ref,
} from 'vue';
import { useI18n } from 'vue-i18n';
import { useRouter } from 'vue-router';
import { useStoreGetters } from 'dashboard/composables/store';

import Button from 'dashboard/components-next/button/Button.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import TabBar from 'dashboard/components-next/tabbar/TabBar.vue';
import ListTable from 'dashboard/components-next/compact-table/ListTable.vue';
import SettingsLayout from '../SettingsLayout.vue';
import BaseSettingsHeader from '../components/BaseSettingsHeader.vue';
import SettingsHeaderAction from '../components/SettingsHeaderAction.vue';
import DataImportsAPI from 'dashboard/api/dataImports';
import NewImportDialog from './NewImportDialog.vue';
import { importSourceLabel } from './importSources';
import {
  POLL_INTERVAL_MS,
  formatDate,
  importStatusLabel,
  importedCount,
  isActiveImport,
  isActiveIntegrationImport,
  statusDotClass,
} from './importStatus';

const { t, te } = useI18n();
const getters = useStoreGetters();
const router = useRouter();

const dataImports = ref([]);
const isLoading = ref(true);
const isRefreshing = ref(false);
const isPolling = ref(false);
const showImportDrawer = ref(false);
const activeTab = ref('import');
let pollTimer;
let isPageActive = false;

const accountId = getters.getCurrentAccountId;

const tabs = computed(() => [
  { key: 'import', label: t('DATA_IMPORTS.TABS.IMPORT') },
  { key: 'export', label: t('DATA_IMPORTS.TABS.EXPORT') },
]);

const activeTabIndex = computed(() =>
  tabs.value.findIndex(tab => tab.key === activeTab.value)
);

const hasActiveImport = computed(() => dataImports.value.some(isActiveImport));
const hasActiveIntegrationImport = computed(() =>
  dataImports.value.some(isActiveIntegrationImport)
);

const dataImportRoute = dataImport => ({
  name: 'settings_data_import_show',
  params: { accountId: accountId.value, dataImportId: dataImport.id },
});

const importTypesFor = dataImport =>
  dataImport.import_types?.length
    ? dataImport.import_types
    : [dataImport.data_type];

const importTypeLabel = dataImport =>
  importTypesFor(dataImport)
    .map(type => {
      if (type === 'contacts') return t('DATA_IMPORTS.TYPES.CONTACTS');
      if (type === 'conversations') {
        return t('DATA_IMPORTS.TYPES.CONVERSATIONS');
      }
      return type;
    })
    .join(', ');

const columns = computed(() => [
  {
    key: 'name',
    sortKey: 'name',
    label: t('DATA_IMPORTS.TABLE.NAME'),
    priority: 'essential',
    minWidth: 14,
    name: true,
    value: row => row.name || t('DATA_IMPORTS.TABLE.UNNAMED'),
  },
  {
    key: 'source',
    sortKey: 'source',
    label: t('DATA_IMPORTS.DETAIL.SOURCE'),
    priority: 'useful',
    minWidth: 9,
    maxWidth: 12,
    value: row => importSourceLabel(row, t),
  },
  {
    key: 'type',
    sortKey: 'type',
    label: t('DATA_IMPORTS.TABLE.TYPE'),
    priority: 'useful',
    minWidth: 9,
    maxWidth: 16,
    value: importTypeLabel,
  },
  {
    key: 'status',
    sortKey: 'status',
    label: t('DATA_IMPORTS.TABLE.STATUS'),
    priority: 'essential',
    minWidth: 10,
    maxWidth: 12,
    value: row => importStatusLabel(row.status, t, te),
  },
  {
    key: 'imported',
    sortKey: 'imported',
    sortValue: importedCount,
    label: t('DATA_IMPORTS.TABLE.IMPORTED'),
    priority: 'useful',
    minWidth: 8,
    maxWidth: 12,
    numeric: true,
    tabular: true,
    value: importedCount,
  },
  {
    key: 'created',
    sortKey: 'created',
    sortValue: row => Date.parse(row.created_at),
    label: t('DATA_IMPORTS.DETAIL.CREATED'),
    priority: 'useful',
    minWidth: 9,
    maxWidth: 16,
    value: row => formatDate(row.created_at),
  },
]);

const fetchImports = async () => {
  const response = await DataImportsAPI.get();
  dataImports.value = response.data.payload || [];
};

const stopPolling = () => {
  if (!pollTimer) return;

  window.clearInterval(pollTimer);
  pollTimer = null;
};

const refreshImportsInBackground = async () => {
  if (
    !isPageActive ||
    isPolling.value ||
    !hasActiveImport.value ||
    document.hidden
  ) {
    return;
  }

  isPolling.value = true;
  try {
    await fetchImports();
  } finally {
    isPolling.value = false;
    if (!hasActiveImport.value) stopPolling();
  }
};

const startPolling = () => {
  stopPolling();
  if (!isPageActive || !hasActiveImport.value) return;

  pollTimer = window.setInterval(refreshImportsInBackground, POLL_INTERVAL_MS);
};

const refresh = async ({ showLoader = true } = {}) => {
  if (showLoader) isLoading.value = true;
  else isRefreshing.value = true;

  try {
    await fetchImports();
  } finally {
    isLoading.value = false;
    isRefreshing.value = false;
    if (isPageActive) {
      if (hasActiveImport.value && !pollTimer) startPolling();
      if (!hasActiveImport.value) stopPolling();
    }
  }
};

const openImport = dataImport => {
  router.push(dataImportRoute(dataImport));
};

const openImportDrawer = () => {
  if (!hasActiveIntegrationImport.value) showImportDrawer.value = true;
};

const onImportCreated = dataImportId => {
  showImportDrawer.value = false;
  router.push({
    name: 'settings_data_import_show',
    params: { accountId: accountId.value, dataImportId },
  });
};

const onTabChanged = tab => {
  if (tab.key === 'export') {
    router.push({
      name: 'settings_data_exports',
      params: { accountId: accountId.value },
    });
    return;
  }
  activeTab.value = tab.key;
};

const handleVisibilityChange = () => {
  if (isPageActive && !document.hidden && hasActiveImport.value) {
    refreshImportsInBackground();
  }
};

onActivated(async () => {
  isPageActive = true;
  await refresh();
  if (!isPageActive) return;

  startPolling();
  document.addEventListener('visibilitychange', handleVisibilityChange);
});

onDeactivated(() => {
  isPageActive = false;
  stopPolling();
  document.removeEventListener('visibilitychange', handleVisibilityChange);
});

onBeforeUnmount(() => {
  isPageActive = false;
  stopPolling();
  document.removeEventListener('visibilitychange', handleVisibilityChange);
});
</script>

<template>
  <SettingsLayout
    :is-loading="isLoading"
    :loading-message="$t('DATA_IMPORTS.LOADING')"
  >
    <template #header>
      <BaseSettingsHeader
        :title="$t('DATA_IMPORTS.HEADER')"
        :description="$t('DATA_IMPORTS.DESCRIPTION')"
      >
        <template #tabs>
          <TabBar
            size="md"
            :tabs="tabs"
            :initial-active-tab="activeTabIndex"
            @tab-changed="onTabChanged"
          />
        </template>
        <template v-if="activeTab === 'import'" #actions>
          <span
            v-if="hasActiveImport"
            class="hidden items-center gap-1.5 text-body-main text-n-slate-11 sm:inline-flex"
          >
            <span class="size-2 rounded-full bg-n-teal-9 animate-pulse" />
            {{
              $t('DATA_IMPORTS.MONITOR.LIVE', {
                seconds: POLL_INTERVAL_MS / 1000,
              })
            }}
          </span>
          <Button
            ghost
            slate
            size="sm"
            icon="i-lucide-refresh-cw"
            :is-loading="isRefreshing"
            :aria-label="$t('DATA_IMPORTS.MONITOR.REFRESH')"
            :title="$t('DATA_IMPORTS.MONITOR.REFRESH')"
            @click="refresh({ showLoader: false })"
          />
          <SettingsHeaderAction
            :label="$t('DATA_IMPORTS.TABLE.NEW_IMPORT')"
            :disabled="hasActiveIntegrationImport"
            :title="
              hasActiveIntegrationImport
                ? $t('DATA_IMPORTS.DRAWER.ACTIVE_IMPORT')
                : undefined
            "
            @click="openImportDrawer"
          />
        </template>
      </BaseSettingsHeader>
    </template>

    <template #body>
      <div
        v-if="!dataImports.length"
        class="flex min-h-80 flex-col items-center justify-center gap-4 rounded-xl border border-n-weak bg-n-solid-1 px-6 py-16 text-center"
      >
        <span
          class="flex size-12 items-center justify-center rounded-full bg-n-alpha-2"
        >
          <Icon icon="i-lucide-database" class="size-5 text-n-slate-11" />
        </span>
        <div class="flex flex-col gap-1">
          <h3 class="text-heading-2 text-n-slate-12">
            {{ $t('DATA_IMPORTS.TABLE.EMPTY') }}
          </h3>
          <p class="max-w-sm text-body-main text-n-slate-11">
            {{ $t('DATA_IMPORTS.TABLE.EMPTY_DESCRIPTION') }}
          </p>
        </div>
        <Button
          size="sm"
          icon="i-lucide-download"
          :label="$t('DATA_IMPORTS.TABLE.NEW_IMPORT')"
          @click="openImportDrawer"
        />
      </div>

      <ListTable
        v-else
        state-key="data-imports"
        :label="$t('DATA_IMPORTS.HEADER')"
        :columns="columns"
        :rows="dataImports"
        :search-placeholder="$t('DATA_IMPORTS.TABLE.SEARCH_PLACEHOLDER')"
        :count-label="count => $t('DATA_IMPORTS.TABLE.COUNT', { n: count })"
        :row-label="row => row.name || $t('DATA_IMPORTS.TABLE.UNNAMED')"
        :row-actions="
          () => [
            {
              action: 'view',
              label: $t('DATA_IMPORTS.TABLE.VIEW'),
              icon: 'i-lucide-eye',
            },
          ]
        "
        clickable
        @row-click="openImport"
        @action="({ row }) => openImport(row)"
      >
        <template #title="{ row }">
          {{ row.name || $t('DATA_IMPORTS.TABLE.UNNAMED') }}
        </template>
        <template #cell-source="{ row }">
          {{ importSourceLabel(row, t) }}
        </template>
        <template #cell-type="{ row }">{{ importTypeLabel(row) }}</template>
        <template #cell-status="{ row }">
          <span class="inline-flex items-center gap-1.5">
            <span
              class="size-2 shrink-0 rounded-full"
              :class="statusDotClass(row.status)"
            />
            {{ importStatusLabel(row.status, t, te) }}
          </span>
        </template>
        <template #cell-imported="{ row }">{{ importedCount(row) }}</template>
        <template #cell-created="{ row }">
          {{ formatDate(row.created_at) }}
        </template>
        <template #card-status="{ row }">
          <span class="block truncate"
            >{{ importSourceLabel(row, t) }} · {{ importTypeLabel(row) }}</span
          >
          <span class="block truncate"
            >{{ importStatusLabel(row.status, t, te) }} ·
            {{
              $t('DATA_IMPORTS.TABLE.IMPORTED_COUNT', {
                count: importedCount(row),
              })
            }}</span
          >
          <span class="block truncate">{{ formatDate(row.created_at) }}</span>
        </template>
      </ListTable>
    </template>
  </SettingsLayout>

  <NewImportDialog
    :show="showImportDrawer"
    :has-active-import="hasActiveIntegrationImport"
    @close="showImportDrawer = false"
    @created="onImportCreated"
  />
</template>
