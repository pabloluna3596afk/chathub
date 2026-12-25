<script setup>
import { useAlert } from 'dashboard/composables';
import { picoSearch } from '@chatwoot/pico-search';
import { useRouter } from 'vue-router';
import Switch from 'dashboard/components-next/switch/Switch.vue';
import BaseSettingsHeader from '../components/BaseSettingsHeader.vue';
import SettingsLayout from '../SettingsLayout.vue';
import { computed, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStoreGetters, useStore } from 'dashboard/composables/store';
import Button from 'dashboard/components-next/button/Button.vue';
import PanelIaStateLegend from 'dashboard/components-next/PanelIa/PanelIaStateLegend.vue';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';

const getters = useStoreGetters();
const store = useStore();
const { t } = useI18n();

const showDeleteConfirmationPopup = ref(false);
const selectedFlow = ref({});
const searchQuery = ref('');

const records = computed(() => getters['flows/getFlows'].value);
const uiFlags = computed(() => getters['flows/getUIFlags'].value);

const filteredRecords = computed(() => {
  const query = searchQuery.value.trim();
  if (!query) return records.value;
  return picoSearch(records.value, query, ['name', 'description', 'category']);
});

const deleteMessage = computed(() => ` ${selectedFlow.value.name}?`);

onMounted(() => {
  store.dispatch('flows/get');
});

const deleteFlow = async id => {
  try {
    await store.dispatch('flows/delete', id);
    useAlert(t('FLOWS.DELETE.API.SUCCESS_MESSAGE'));
  } catch (error) {
    useAlert(t('FLOWS.DELETE.API.ERROR_MESSAGE'));
  }
};

const openDeletePopup = response => {
  showDeleteConfirmationPopup.value = true;
  selectedFlow.value = response;
};

const closeDeletePopup = () => {
  showDeleteConfirmationPopup.value = false;
};

const confirmDeletion = () => {
  closeDeletePopup();
  deleteFlow(selectedFlow.value.id);
};

const router = useRouter();
const toggling = ref({});
const flowDescription = row =>
  row.description || t('FLOWS.LIST.NO_DESCRIPTION');
const flowCategory = row => row.category || t('FLOWS.LIST.NO_CATEGORY');
const columns = computed(() => [
  { key: 'name', label: t('FLOWS.LIST.TABLE_HEADER.NAME') },
  {
    key: 'description',
    label: t('ATTRIBUTES_MGMT.LIST.TABLE_HEADER.DESCRIPTION'),
    value: flowDescription,
  },
  {
    key: 'category',
    label: t('FLOWS.LIST.TABLE_HEADER.CATEGORY'),
    value: flowCategory,
    class: 'w-36',
  },
  { key: 'active', label: t('FLOWS.LIST.TABLE_HEADER.STATUS'), class: 'w-36' },
]);
const rowActions = () => [
  { action: 'edit', label: t('FLOWS.EDIT.TOOLTIP'), icon: 'i-lucide-pencil' },
  {
    action: 'delete',
    label: t('FLOWS.DELETE.TOOLTIP'),
    icon: 'i-lucide-trash',
  },
];
const handleAction = ({ row, action }) => {
  if (action === 'edit')
    router.push({ name: 'flows_edit', params: { flowId: row.id } });
  if (action === 'delete') openDeletePopup(row);
};
const toggleActive = async (row, active) => {
  if (toggling.value[row.id]) return;
  toggling.value[row.id] = true;
  try {
    await store.dispatch('flows/update', { id: row.id, active });
  } catch {
    useAlert(t('FLOWS.EDIT.API.ERROR_MESSAGE'));
  } finally {
    toggling.value[row.id] = false;
  }
};
</script>

<template>
  <SettingsLayout
    :no-records-message="$t('FLOWS.LIST.404')"
    :no-records-found="!records.length"
    :is-loading="uiFlags.isFetching"
    :loading-message="$t('FLOWS.LOADING')"
    feature-name="flows_v1"
  >
    <template #header>
      <BaseSettingsHeader
        v-model:search-query="searchQuery"
        :title="$t('FLOWS.HEADER')"
        :description="$t('FLOWS.DESCRIPTION')"
        :link-text="$t('FLOWS.LEARN_MORE')"
        :search-placeholder="$t('FLOWS.SEARCH_PLACEHOLDER')"
        feature-name="flows_v1"
      >
        <template v-if="records?.length" #count>
          <span class="text-body-main text-n-slate-11">
            {{ $t('FLOWS.COUNT', { n: records.length }) }}
          </span>
        </template>
        <template #actions>
          <router-link :to="{ name: 'flows_new' }">
            <Button :label="$t('FLOWS.HEADER_BTN_TXT')" size="sm" />
          </router-link>
        </template>
      </BaseSettingsHeader>
      <PanelIaStateLegend class="mt-3" />
    </template>
    <template #loading>
      <CompactTable is-loading :label="$t('FLOWS.HEADER')" :columns="columns" />
    </template>
    <template #body>
      <div
        v-if="!filteredRecords.length"
        class="px-4 py-8 text-center text-n-slate-11"
      >
        {{ searchQuery ? $t('FLOWS.NO_RESULTS') : $t('FLOWS.LIST.404') }}
      </div>
      <CompactTable
        v-else
        :label="$t('FLOWS.HEADER')"
        :columns="columns"
        :rows="filteredRecords"
        :row-actions="rowActions"
        @action="handleAction"
      >
        <template #meta="{ row }">
          {{ flowDescription(row) }} &middot; {{ flowCategory(row) }}
        </template>
        <template #cell-active="{ row }">
          <div class="flex items-center gap-2">
            <Switch
              :model-value="row.active"
              :disabled="toggling[row.id]"
              :aria-label="row.name"
              @update:model-value="toggleActive(row, $event)"
            /><span>{{
              row.active ? $t('FLOWS.LIST.ACTIVE') : $t('FLOWS.LIST.INACTIVE')
            }}</span>
          </div>
        </template>
        <template #trailing="{ row }">
          <Switch
            :model-value="row.active"
            :disabled="toggling[row.id]"
            :aria-label="row.name"
            @update:model-value="toggleActive(row, $event)"
          />
        </template>
      </CompactTable>
      <woot-delete-modal
        v-model:show="showDeleteConfirmationPopup"
        :on-close="closeDeletePopup"
        :on-confirm="confirmDeletion"
        :title="$t('FLOWS.DELETE.CONFIRM.TITLE')"
        :message="$t('FLOWS.DELETE.CONFIRM.MESSAGE')"
        :message-value="deleteMessage"
        :confirm-text="$t('FLOWS.DELETE.CONFIRM.YES')"
        :reject-text="$t('FLOWS.DELETE.CONFIRM.NO')"
      />
    </template>
  </SettingsLayout>
</template>
