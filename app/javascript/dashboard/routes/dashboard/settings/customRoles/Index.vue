<script setup>
import { useAlert } from 'dashboard/composables';
import SettingsLayout from '../SettingsLayout.vue';
import BaseSettingsHeader from '../components/BaseSettingsHeader.vue';
import SettingsHeaderAction from '../components/SettingsHeaderAction.vue';
import CustomRoleModal from './component/CustomRoleModal.vue';
import { getI18nKey } from 'dashboard/routes/dashboard/settings/helper/settingsHelper';
import CustomRolePaywall from './component/CustomRolePaywall.vue';
import { computed, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { picoSearch } from '@chatwoot/pico-search';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';
import ListTable from 'dashboard/components-next/compact-table/ListTable.vue';

const store = useStore();
const { t } = useI18n();

const showCustomRoleModal = ref(false);
const customRoleModalMode = ref('add');
const selectedRole = ref(null);
const loading = ref({});
const showDeleteConfirmationPopup = ref(false);
const activeResponse = ref({});

const records = useMapGetter('customRole/getCustomRoles');

const searchRecords = (items, query) =>
  picoSearch(items, query, ['name', 'description']);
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
  {
    priority: 'essential',
    minWidth: 14,
    maxWidth: 24,
    name: true,
    key: 'name',
    sortKey: 'name',
    label: t('CUSTOM_ROLE.LIST.TABLE_HEADER.NAME'),
  },
  {
    priority: 'useful',
    minWidth: 14,
    maxWidth: 24,
    name: true,
    subtitle: true,
    key: 'description',
    label: t('CUSTOM_ROLE.LIST.TABLE_HEADER.DESCRIPTION'),
  },
  {
    priority: 'extra',
    minWidth: 16,
    maxWidth: 28,
    name: true,
    key: 'permissions',
    filter: {
      options: [
        ...new Set(records.value.flatMap(role => role.permissions)),
      ].map(value => ({
        value,
        label: t(getI18nKey('CUSTOM_ROLE.PERMISSIONS', value)),
      })),
      matches: (row, value) => row.permissions.includes(value),
    },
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
        :title="$t('CUSTOM_ROLE.HEADER')"
        :description="$t('CUSTOM_ROLE.DESCRIPTION')"
        :link-text="$t('CUSTOM_ROLE.LEARN_MORE')"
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
      <ListTable
        v-else
        :search="searchRecords"
        :search-placeholder="$t('CUSTOM_ROLE.SEARCH_PLACEHOLDER')"
        :count-label="count => t('CUSTOM_ROLE.COUNT', { n: count })"
        :label="$t('CUSTOM_ROLE.HEADER')"
        :columns="columns"
        :rows="records"
        :row-actions="rowActions"
        :empty-message="$t('CUSTOM_ROLE.LIST.404')"
        @action="handleAction"
      >
        <template #meta="{ row }">
          {{ row.description }} &middot; {{ formattedPermissions(row) }}
        </template>
      </ListTable>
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
