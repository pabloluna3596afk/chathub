<script setup>
import { computed, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { convertSecondsToTimeUnit } from '@chatwoot/utils';
import { picoSearch } from '@chatwoot/pico-search';
import { useAlert } from 'dashboard/composables';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import AddSLA from './AddSLA.vue';
import SettingsLayout from '../SettingsLayout.vue';
import BaseSettingsHeader from '../components/BaseSettingsHeader.vue';
import SettingsHeaderAction from '../components/SettingsHeaderAction.vue';
import SLAPaywallEnterprise from './SLAPaywallEnterprise.vue';
import ListTable from 'dashboard/components-next/compact-table/ListTable.vue';

const { t } = useI18n();
const store = useStore();
const records = useMapGetter('sla/getSLA');
const uiFlags = useMapGetter('sla/getUIFlags');
const currentUser = useMapGetter('getCurrentUser');
const accountId = useMapGetter('getCurrentAccountId');
const isFeatureEnabled = useMapGetter('accounts/isFeatureEnabledonAccount');
const isOnChatwootCloud = useMapGetter('globalConfig/isOnChatwootCloud');
const isBehindAPaywall = computed(
  () => !isFeatureEnabled.value(accountId.value, 'sla')
);
const isSuperAdmin = computed(() => currentUser.value.type === 'SuperAdmin');
const loading = ref({});
const showAddPopup = ref(false);
const showDeleteConfirmationPopup = ref(false);
const selectedResponse = ref({});
const deleteMessage = computed(() => ' ' + selectedResponse.value.name);

const displayTime = threshold => {
  if (threshold === null || threshold === undefined || threshold === '')
    return '';
  const { time, unit } = convertSecondsToTimeUnit(threshold, {
    minute: 'm',
    hour: 'h',
    day: 'd',
  });
  return time ? String(time) + unit : '';
};
const columns = computed(() => [
  {
    key: 'name',
    sortKey: 'name',
    label: t('SLA.LIST.TABLE_HEADER.SLA'),
    priority: 'essential',
    minWidth: 14,
    name: true,
  },
  {
    key: 'business_hours',
    sortKey: 'business_hours',
    label: t('SLA.LIST.TABLE_HEADER.BUSINESS_HOURS'),
    priority: 'useful',
    minWidth: 12,
    maxWidth: 16,
    value: row =>
      t(
        row.only_during_business_hours
          ? 'SLA.LIST.BUSINESS_HOURS_ON'
          : 'SLA.LIST.BUSINESS_HOURS_OFF'
      ),
    filter: {
      value: row => row.only_during_business_hours,
      options: [
        { value: true, label: t('SLA.LIST.BUSINESS_HOURS_ON') },
        { value: false, label: t('SLA.LIST.BUSINESS_HOURS_OFF') },
      ],
    },
  },
  ...[
    ['first_response_time_threshold', 'FIRST_RESPONSE'],
    ['next_response_time_threshold', 'NEXT_RESPONSE'],
    ['resolution_time_threshold', 'RESOLUTION'],
  ].map(([key, label]) => ({
    key,
    sortKey: key,
    sortValue: row => row[key],
    label: t('SLA.LIST.TABLE_HEADER.' + label),
    value: row => displayTime(row[key]),
    priority: 'useful',
    minWidth: 10,
    maxWidth: 16,
    tabular: true,
  })),
]);
const searchRecords = (items, query) =>
  picoSearch(items, query, ['name', 'description']);
onMounted(() => store.dispatch('sla/get'));
const openAddPopup = () => {
  if (!isBehindAPaywall.value) showAddPopup.value = true;
};
const hideAddPopup = () => {
  showAddPopup.value = false;
};
const openDeletePopup = response => {
  selectedResponse.value = response;
  showDeleteConfirmationPopup.value = true;
};
const closeDeletePopup = () => {
  showDeleteConfirmationPopup.value = false;
};
const getSlaMenuItems = sla => [
  {
    action: 'delete',
    label: t('SLA.FORM.DELETE'),
    icon: 'i-lucide-trash',
    disabled: !!loading.value[sla.id],
  },
];
const confirmDeletion = async () => {
  const { id } = selectedResponse.value;
  loading.value[id] = true;
  closeDeletePopup();
  try {
    await store.dispatch('sla/delete', id);
    useAlert(t('SLA.DELETE.API.SUCCESS_MESSAGE'));
  } catch {
    useAlert(t('SLA.DELETE.API.ERROR_MESSAGE'));
  } finally {
    loading.value[id] = false;
  }
};
</script>

<template>
  <SettingsLayout
    :is-loading="uiFlags.isFetching"
    :loading-message="$t('SLA.LOADING')"
  >
    <template #header>
      <BaseSettingsHeader
        :title="$t('SLA.HEADER')"
        :description="$t('SLA.DESCRIPTION')"
        :link-text="$t('SLA.LEARN_MORE')"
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
        @upgrade="
          $router.push({
            name: 'billing_settings_index',
            params: { accountId },
          })
        "
      />
      <ListTable
        v-else
        :search="searchRecords"
        :search-placeholder="$t('SLA.SEARCH_PLACEHOLDER')"
        :count-label="count => t('SLA.COUNT', { n: count })"
        :label="$t('SLA.HEADER')"
        :columns="columns"
        :rows="records"
        :row-actions="getSlaMenuItems"
        :empty-message="$t('SLA.LIST.404')"
        @action="({ row }) => openDeletePopup(row)"
      >
        <template #title-note="{ row }">
          <span class="truncate text-n-slate-11">{{ row.description }}</span>
        </template>
        <template #card-status="{ row }">
          <span v-if="row.description" class="block">{{
            row.description
          }}</span>
          <span
            v-for="column in columns.slice(1)"
            :key="column.key"
            class="block"
          >
            {{ column.label }} {{ column.value(row) }}
          </span>
        </template>
      </ListTable>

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
        :confirm-text="$t('SLA.DELETE.CONFIRM.YES')"
        :reject-text="$t('SLA.DELETE.CONFIRM.NO')"
      />
    </template>
  </SettingsLayout>
</template>
