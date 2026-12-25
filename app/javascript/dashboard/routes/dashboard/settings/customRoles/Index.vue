<script setup>
import { useAlert } from 'dashboard/composables';
import SettingsLayout from '../SettingsLayout.vue';
import BaseSettingsHeader from '../components/BaseSettingsHeader.vue';
import SettingsHeaderAction from '../components/SettingsHeaderAction.vue';
import ListNoResults from 'dashboard/components-next/list-toolbar/ListNoResults.vue';
import CustomRoleModal from './component/CustomRoleModal.vue';
import { getI18nKey } from 'dashboard/routes/dashboard/settings/helper/settingsHelper';
import CustomRolePaywall from './component/CustomRolePaywall.vue';
import { computed, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { picoSearch } from '@chatwoot/pico-search';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';

const store = useStore();
const { t } = useI18n();

const showCustomRoleModal = ref(false);
const customRoleModalMode = ref('add');
const selectedRole = ref(null);
const loading = ref({});
const showDeleteConfirmationPopup = ref(false);
const activeResponse = ref({});
const searchQuery = ref('');

const records = useMapGetter('customRole/getCustomRoles');

const filteredRecords = computed(() => {
  const query = searchQuery.value.trim();
  if (!query) return records.value;
  return picoSearch(records.value, query, ['name', 'description']);
});
const uiFlags = useMapGetter('customRole/getUIFlags');

const deleteConfirmText = computed(
  () => `${t('CUSTOM_ROLE.DELETE.CONFIRM.YES')} ${activeResponse.value.name}`
);

const deleteRejectText = computed(
  () => `${t('CUSTOM_ROLE.DELETE.CONFIRM.NO')} ${activeResponse.value.name}`
);

const deleteMessage = computed(() => {
  return ` ${activeResponse.value.name} ? `;
});

const isFeatureEnabledOnAccount = useMapGetter(
  'accounts/isFeatureEnabledonAccount'
);

const currentAccountId = useMapGetter('getCurrentAccountId');

const isBehindAPaywall = computed(() => {
  return !isFeatureEnabledOnAccount.value(
    currentAccountId.value,
    'custom_roles'
  );
});

const fetchCustomRoles = async () => {
  try {
    await store.dispatch('customRole/getCustomRole');
  } catch (error) {
    // Ignore Error
  }
};

onMounted(() => {
  fetchCustomRoles();
});

const formattedPermissions = role =>
  role.permissions
    .map(event => t(getI18nKey('CUSTOM_ROLE.PERMISSIONS', event)))
    .join(', ');
const columns = computed(() => [
  { key: 'name', label: t('CUSTOM_ROLE.LIST.TABLE_HEADER.NAME') },
  { key: 'description', label: t('CUSTOM_ROLE.LIST.TABLE_HEADER.DESCRIPTION') },
  {
    key: 'permissions',
    label: t('CUSTOM_ROLE.LIST.TABLE_HEADER.PERMISSIONS'),
    value: formattedPermissions,
  },
]);
const rowActions = role => [
  {
    action: 'edit',
    label: t('CUSTOM_ROLE.EDIT.BUTTON_TEXT'),
    icon: 'i-lucide-pencil',
  },
  {
    action: 'delete',
    label: t('CUSTOM_ROLE.DELETE.BUTTON_TEXT'),
    icon: 'i-lucide-trash',
    disabled: !!loading.value[role.id],
  },
];
const showAlertMessage = message => {
  loading.value[activeResponse.value.id] = false;
  activeResponse.value = {};
  useAlert(message);
};

const openAddModal = () => {
  if (isBehindAPaywall.value) return;
  customRoleModalMode.value = 'add';
  selectedRole.value = null;
  showCustomRoleModal.value = true;
};

const openEditModal = role => {
  customRoleModalMode.value = 'edit';
  selectedRole.value = role;
  showCustomRoleModal.value = true;
};

const hideCustomRoleModal = () => {
  selectedRole.value = null;
  showCustomRoleModal.value = false;
};

const openDeletePopup = response => {
  showDeleteConfirmationPopup.value = true;
  activeResponse.value = response;
};

const closeDeletePopup = () => {
  showDeleteConfirmationPopup.value = false;
};

const deleteCustomRole = async id => {
  try {
    await store.dispatch('customRole/deleteCustomRole', id);
    showAlertMessage(t('CUSTOM_ROLE.DELETE.API.SUCCESS_MESSAGE'));
  } catch (error) {
    const errorMessage =
      error?.message || t('CUSTOM_ROLE.DELETE.API.ERROR_MESSAGE');
    showAlertMessage(errorMessage);
  }
};

const confirmDeletion = () => {
  loading[activeResponse.value.id] = true;
  closeDeletePopup();
  deleteCustomRole(activeResponse.value.id);
};
const handleAction = ({ row, action }) => {
  if (action === 'edit') openEditModal(row);
  if (action === 'delete') openDeletePopup(row);
};
</script>

<template>
  <SettingsLayout
    :is-loading="uiFlags.fetchingList"
    :loading-message="$t('CUSTOM_ROLE.LOADING')"
    :no-records-found="!records.length && !isBehindAPaywall"
    :no-records-message="$t('CUSTOM_ROLE.LIST.404')"
  >
    <template #header>
      <BaseSettingsHeader
        v-model:search-query="searchQuery"
        :title="$t('CUSTOM_ROLE.HEADER')"
        :description="$t('CUSTOM_ROLE.DESCRIPTION')"
        :link-text="$t('CUSTOM_ROLE.LEARN_MORE')"
        :search-placeholder="$t('CUSTOM_ROLE.SEARCH_PLACEHOLDER')"
        :count="filteredRecords.length"
        :total-label="
          records.length ? $t('CUSTOM_ROLE.COUNT', { n: records.length }) : ''
        "
        feature-name="canned_responses"
      >
        <template #actions>
          <SettingsHeaderAction
            :label="$t('CUSTOM_ROLE.HEADER_BTN_TXT')"
            :disabled="isBehindAPaywall"
            @click="openAddModal"
          />
        </template>
      </BaseSettingsHeader>
    </template>

    <template #loading>
      <CompactTable
        is-loading
        :label="$t('CUSTOM_ROLE.HEADER')"
        :columns="columns"
      />
    </template>
    <template #body>
      <CustomRolePaywall v-if="isBehindAPaywall" />
      <CompactTable
        v-else
        :label="$t('CUSTOM_ROLE.HEADER')"
        :columns="columns"
        :rows="filteredRecords"
        :row-actions="rowActions"
        :empty-message="$t('CUSTOM_ROLE.LIST.404')"
        @action="handleAction"
      >
        <template v-if="searchQuery.trim()" #empty>
          <ListNoResults :query="searchQuery" @clear="searchQuery = ''" />
        </template>
        <template #meta="{ row }">
          {{ row.description }} &middot; {{ formattedPermissions(row) }}
        </template>
      </CompactTable>
    </template>

    <woot-modal
      v-model:show="showCustomRoleModal"
      :on-close="hideCustomRoleModal"
    >
      <CustomRoleModal
        :mode="customRoleModalMode"
        :selected-role="selectedRole"
        @close="hideCustomRoleModal"
      />
    </woot-modal>

    <woot-delete-modal
      v-model:show="showDeleteConfirmationPopup"
      :on-close="closeDeletePopup"
      :on-confirm="confirmDeletion"
      :title="$t('CUSTOM_ROLE.DELETE.CONFIRM.TITLE')"
      :message="$t('CUSTOM_ROLE.DELETE.CONFIRM.MESSAGE')"
      :message-value="deleteMessage"
      :confirm-text="deleteConfirmText"
      :reject-text="deleteRejectText"
    />
  </SettingsLayout>
</template>
