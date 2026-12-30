<script setup>
import { useAlert } from 'dashboard/composables';
import SettingsLayout from '../SettingsLayout.vue';
import BaseSettingsHeader from '../components/BaseSettingsHeader.vue';
import SettingsHeaderAction from '../components/SettingsHeaderAction.vue';
import ListNoResults from 'dashboard/components-next/list-toolbar/ListNoResults.vue';
import CustomRoleModal from './component/CustomRoleModal.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import MenuPopover from 'dashboard/components-next/dropdown-menu/MenuPopover.vue';
import { CHAT_ACTION_TOOLTIP_CLASS } from 'dashboard/helper/chatActionTooltip';
import { useAccount } from 'dashboard/composables/useAccount';
import {
  roleContactVisibility,
  roleContactExport,
} from 'dashboard/helper/contactPermissions';
import { computed, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { picoSearch } from '@chatwoot/pico-search';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';

const store = useStore();
const { currentAccount, accountScopedRoute } = useAccount();
const agents = useMapGetter('agents/getAgents');
const openedMenu = ref(null);
const { t } = useI18n();

const showCustomRoleModal = ref(false);
const customRoleModalMode = ref('add');
const selectedRole = ref(null);
const loading = ref({});
const showDeleteConfirmationPopup = ref(false);
const activeResponse = ref({});
const searchQuery = ref('');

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

const customRoles = useMapGetter('customRole/getCustomRoles');
const records = computed(() => {
  const roles = [
    {
      id: 'administrator',
      name: t('CUSTOM_ROLE.BASIC.ADMINISTRATOR'),
      basic: true,
    },
    { id: 'agent', name: t('CUSTOM_ROLE.BASIC.AGENT'), basic: true },
    ...(!isBehindAPaywall.value ? customRoles.value : []),
  ];
  return roles.map(role => ({
    ...role,
    people: agents.value.filter(agent =>
      role.basic
        ? agent.role === role.id &&
          (role.id === 'administrator' || !agent.custom_role_id)
        : agent.role !== 'administrator' && agent.custom_role_id === role.id
    ).length,
  }));
});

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

const fetchCustomRoles = async () => {
  try {
    await store.dispatch('customRole/getCustomRole');
  } catch (error) {
    // Ignore Error
  }
};

onMounted(() => {
  store.dispatch('agents/get');
  if (!isBehindAPaywall.value) fetchCustomRoles();
});

const contactVisibility = role => {
  if (role.id === 'administrator') return 'all';
  if (role.id === 'agent')
    return currentAccount.value.settings.agent_contact_visibility;
  return roleContactVisibility(role.permissions);
};
const visibilityLabel = role =>
  t(`CUSTOM_ROLE.CONTACT_ACCESS.${contactVisibility(role).toUpperCase()}`);
const canDownload = role => {
  if (
    !isFeatureEnabledOnAccount.value(
      currentAccountId.value,
      'customer_data_export'
    )
  )
    return false;
  if (role.id === 'administrator') return true;
  if (role.id === 'agent')
    return currentAccount.value.settings.agent_contact_export;
  return roleContactExport(role.permissions);
};
const downloadLabel = role =>
  t(
    canDownload(role)
      ? 'CUSTOM_ROLE.CONTACT_ACCESS.YES'
      : 'CUSTOM_ROLE.CONTACT_ACCESS.NO'
  );
const columns = computed(() => [
  { key: 'name', label: t('CUSTOM_ROLE.LIST.TABLE_HEADER.NAME') },
  { key: 'people', label: t('CUSTOM_ROLE.LIST.TABLE_HEADER.PEOPLE') },
  {
    key: 'visibility',
    label: t('CUSTOM_ROLE.CONTACT_ACCESS.COLUMN'),
    value: visibilityLabel,
  },
  {
    key: 'download',
    label: t('CUSTOM_ROLE.CONTACT_ACCESS.EXPORT'),
    value: downloadLabel,
  },
]);
const roleActions = role => [
  {
    items: [
      {
        action: 'edit',
        label: t('CUSTOM_ROLE.EDIT.BUTTON_TEXT'),
        icon: 'i-lucide-pencil',
      },
    ],
  },
  ...(!role.basic
    ? [
        {
          items: [
            {
              action: 'delete',
              label: t('CUSTOM_ROLE.DELETE.BUTTON_TEXT'),
              icon: 'i-lucide-trash',
              disabled: !!loading.value[role.id],
            },
          ],
        },
      ]
    : []),
];
const toggleMenu = id => {
  openedMenu.value = openedMenu.value === id ? null : id;
};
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
  loading.value[activeResponse.value.id] = true;
  closeDeletePopup();
  deleteCustomRole(activeResponse.value.id);
};
const handleAction = ({ row, action }) => {
  openedMenu.value = null;
  if (action === 'edit') openEditModal(row);
  if (action === 'delete') openDeletePopup(row);
};
</script>

<template>
  <SettingsLayout
    :is-loading="uiFlags.fetchingList"
    :loading-message="$t('CUSTOM_ROLE.LOADING')"
  >
    <template #header>
      <BaseSettingsHeader
        v-model:search-query="searchQuery"
        :title="$t('CUSTOM_ROLE.HEADER')"
        :description="$t('CUSTOM_ROLE.DESCRIPTION')"
        :search-placeholder="$t('CUSTOM_ROLE.SEARCH_PLACEHOLDER')"
        :count="filteredRecords.length"
        :total-label="
          records.length ? $t('CUSTOM_ROLE.COUNT', { n: records.length }) : ''
        "
      >
        <template #actions>
          <SettingsHeaderAction
            :label="$t('CUSTOM_ROLE.HEADER_BTN_TXT')"
            :disabled="isBehindAPaywall"
            :aria-describedby="
              isBehindAPaywall ? 'custom-role-plan' : undefined
            "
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
      <CompactTable
        :label="$t('CUSTOM_ROLE.HEADER')"
        :columns="columns"
        :rows="filteredRecords"
        :empty-message="$t('CUSTOM_ROLE.LIST.404')"
      >
        <template v-if="searchQuery.trim()" #empty>
          <ListNoResults :query="searchQuery" @clear="searchQuery = ''" />
        </template>
        <template #title="{ row }">
          <span class="inline-flex items-center gap-2">
            {{ row.name }}
            <span
              v-if="row.basic"
              class="text-xs font-normal text-n-slate-11"
              >{{ $t('CUSTOM_ROLE.BASIC.LABEL') }}</span
            >
            <span
              v-if="row.id === 'administrator'"
              v-tooltip="{
                content: $t('CUSTOM_ROLE.BASIC.ADMIN_HELP'),
                placement: 'bottom',
                popperClass: CHAT_ACTION_TOOLTIP_CLASS,
              }"
              tabindex="0"
              :aria-label="$t('CUSTOM_ROLE.BASIC.ADMIN_HELP')"
              class="i-lucide-info size-3.5 shrink-0 text-n-slate-11"
            />
          </span>
        </template>
        <template #meta="{ row }">
          {{ $t('CUSTOM_ROLE.PEOPLE_COUNT', { n: row.people }) }}
        </template>
        <template #card-status="{ row }">
          {{ visibilityLabel(row) }} &middot;
          {{ $t('CUSTOM_ROLE.CONTACT_ACCESS.EXPORT') }}:
          {{ downloadLabel(row) }}
        </template>
        <template #cell-download="{ row }">
          <div class="flex w-full items-center justify-between gap-2">
            <span>{{ downloadLabel(row) }}</span>
            <MenuPopover
              v-if="row.id !== 'administrator'"
              :open="openedMenu === row.id"
              chat-menu
              show-section-dividers
              :menu-sections="roleActions(row)"
              :label="$t('CUSTOM_ROLE.ACTIONS', { name: row.name })"
              @update:open="openedMenu = $event ? row.id : null"
              @action="handleAction({ row, action: $event.action })"
            >
              <template #trigger>
                <Button
                  v-tooltip="{
                    content: $t('CUSTOM_ROLE.ACTIONS', { name: row.name }),
                    placement: 'bottom',
                    popperClass: CHAT_ACTION_TOOLTIP_CLASS,
                  }"
                  icon="i-lucide-ellipsis-vertical"
                  intent="tertiary"
                  size="xs"
                  :aria-label="$t('CUSTOM_ROLE.ACTIONS', { name: row.name })"
                  aria-haspopup="dialog"
                  :aria-expanded="openedMenu === row.id"
                  @click="toggleMenu(row.id)"
                />
              </template>
            </MenuPopover>
          </div>
        </template>
        <template #trailing="{ row }">
          <MenuPopover
            v-if="row.id !== 'administrator'"
            :open="openedMenu === row.id"
            chat-menu
            show-section-dividers
            :menu-sections="roleActions(row)"
            :label="$t('CUSTOM_ROLE.ACTIONS', { name: row.name })"
            @update:open="openedMenu = $event ? row.id : null"
            @action="handleAction({ row, action: $event.action })"
          >
            <template #trigger>
              <Button
                icon="i-lucide-ellipsis-vertical"
                intent="tertiary"
                size="xs"
                :aria-label="$t('CUSTOM_ROLE.ACTIONS', { name: row.name })"
                aria-haspopup="dialog"
                :aria-expanded="openedMenu === row.id"
                @click="toggleMenu(row.id)"
              />
            </template>
          </MenuPopover>
        </template>
      </CompactTable>
      <p
        v-if="isBehindAPaywall"
        id="custom-role-plan"
        class="mt-4 text-sm text-n-slate-11"
      >
        {{ $t('CUSTOM_ROLE.PLAN_LINE') }}
        <router-link
          :to="accountScopedRoute('billing_settings_index')"
          class="text-n-brand hover:text-n-brand/80"
        >
          {{ $t('CUSTOM_ROLE.PLAN_LINK') }}
        </router-link>
      </p>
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
