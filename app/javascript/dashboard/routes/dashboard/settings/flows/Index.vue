<script setup>
import { useAlert } from 'dashboard/composables';
import { picoSearch } from '@chatwoot/pico-search';
import { useRouter } from 'vue-router';
import Switch from 'dashboard/components-next/switch/Switch.vue';
import BaseSettingsHeader from '../components/BaseSettingsHeader.vue';
import SettingsHeaderAction from '../components/SettingsHeaderAction.vue';
import SettingsLayout from '../SettingsLayout.vue';
import { computed, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStoreGetters, useStore } from 'dashboard/composables/store';
import PanelIaStateLegend from 'dashboard/components-next/PanelIa/PanelIaStateLegend.vue';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';
import ListTable from 'dashboard/components-next/compact-table/ListTable.vue';

const getters = useStoreGetters();
const store = useStore();
const { t } = useI18n();

const showDeleteConfirmationPopup = ref(false);
const selectedFlow = ref({});

const records = computed(() => getters['flows/getFlows'].value);
const uiFlags = computed(() => getters['flows/getUIFlags'].value);

const searchRecords = (items, query) =>
  picoSearch(items, query, ['name', 'description', 'category']);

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
  {
    priority: 'essential',
    minWidth: 14,
    maxWidth: 24,
    name: true,
    key: 'name',
    sortKey: 'name',
    label: t('FLOWS.LIST.TABLE_HEADER.NAME'),
  },
  {
    priority: 'extra',
    minWidth: 14,
    maxWidth: 24,
    name: true,
    subtitle: true,
    key: 'description',
    label: t('ATTRIBUTES_MGMT.LIST.TABLE_HEADER.DESCRIPTION'),
    value: flowDescription,
  },
  {
    priority: 'useful',
    minWidth: 10,
    maxWidth: 16,
    name: true,
    subtitle: true,
    key: 'category',
    filter: {
      value: row => row.category,
      options: [
        ...new Set(records.value.map(row => row.category).filter(Boolean)),
      ].map(value => ({ value, label: value })),
    },
    sortKey: 'category',
    label: t('FLOWS.LIST.TABLE_HEADER.CATEGORY'),
    value: flowCategory,
  },
  {
    priority: 'essential',
    minWidth: 10,
    maxWidth: 16,
    key: 'active',
    label: t('FLOWS.LIST.TABLE_HEADER.STATUS'),
    sortKey: 'active',
    value: row => t(row.active ? 'FLOWS.LIST.ACTIVE' : 'FLOWS.LIST.INACTIVE'),
    cardValueVisible: () => true,
    filter: {
      options: [
        { value: true, label: t('FLOWS.LIST.ACTIVE') },
        { value: false, label: t('FLOWS.LIST.INACTIVE') },
      ],
    },
  },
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
        :title="$t('FLOWS.HEADER')"
        :description="$t('FLOWS.DESCRIPTION')"
        :link-text="$t('FLOWS.LEARN_MORE')"
        feature-name="flows_v1"
      >
        <template #actions>
          <router-link :to="{ name: 'flows_new' }">
            <SettingsHeaderAction :label="$t('FLOWS.HEADER_BTN_TXT')" />
          </router-link>
        </template>
      </BaseSettingsHeader>
      <PanelIaStateLegend class="mt-3" />
    </template>
    <template #loading>
      <CompactTable is-loading :label="$t('FLOWS.HEADER')" :columns="columns" />
    </template>
    <template #body>
      <ListTable
        :search="searchRecords"
        :search-placeholder="$t('FLOWS.SEARCH_PLACEHOLDER')"
        :count-label="count => t('FLOWS.COUNT', { n: count })"
        :label="$t('FLOWS.HEADER')"
        :columns="columns"
        :rows="records"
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
      </ListTable>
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
