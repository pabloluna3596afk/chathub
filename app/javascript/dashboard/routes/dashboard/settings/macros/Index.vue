<script setup>
import SettingsPresetLibrary from 'dashboard/components-next/preset/SettingsPresetLibrary.vue';
import { useAlert } from 'dashboard/composables';
import { picoSearch } from '@chatwoot/pico-search';
import ListTable from 'dashboard/components-next/compact-table/ListTable.vue';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';
import BaseSettingsHeader from '../components/BaseSettingsHeader.vue';
import SettingsHeaderAction from '../components/SettingsHeaderAction.vue';
import SettingsLayout from '../SettingsLayout.vue';
import { computed, onMounted, ref } from 'vue';
import { useRouter } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useMacros } from 'dashboard/composables/useMacros';
import { usePolicy } from 'dashboard/composables/usePolicy';
import { INSTALLATION_TYPES } from 'dashboard/constants/installationTypes';
import {
  useStoreGetters,
  useStore,
  useMapGetter,
} from 'dashboard/composables/store';
import Button from 'dashboard/components-next/button/Button.vue';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import EmptyStateLayout from 'dashboard/components-next/EmptyStateLayout.vue';
import InfoChip from 'dashboard/components-next/ListCard/InfoChip.vue';
import ListCard from 'dashboard/components-next/ListCard/ListCard.vue';
import { useAdmin } from 'dashboard/composables/useAdmin';
import { describeMacroActions } from './macroDescription';
import { resolveSidebarUpgradeFeature } from 'dashboard/components-next/sidebar/sidebarUpgradeBadge';

const getters = useStoreGetters();
const store = useStore();
const { t } = useI18n();
const router = useRouter();
const { isAdmin } = useAdmin();
const { getMacroDropdownValues } = useMacros();
const { checkInstallationType } = usePolicy();
const currentUser = useMapGetter('getCurrentUser');
const isFeatureEnabledonAccount = useMapGetter(
  'accounts/isFeatureEnabledonAccount'
);
const accountId = computed(() => getters.getCurrentAccountId.value);
const isUpgradeLocked = computed(
  () =>
    resolveSidebarUpgradeFeature('macros_wrapper', {
      isFeatureEnabled: flag =>
        isFeatureEnabledonAccount.value(accountId.value, flag),
      isSupportedInstallation:
        currentUser.value?.type !== 'SuperAdmin' &&
        checkInstallationType([INSTALLATION_TYPES.CLOUD]),
    }) !== ''
);

const showDeleteConfirmationPopup = ref(false);
const selectedMacro = ref({});
const duplicatingId = ref(null);

const records = computed(() => getters['macros/getMacros'].value);
const uiFlags = computed(() => getters['macros/getUIFlags'].value);
const upgradePreviewMacros = computed(() => [
  {
    id: 'welcome',
    title: t('SIDEBAR.UPGRADE_PREVIEW.MACROS.WELCOME_TITLE'),
    description: t('SIDEBAR.UPGRADE_PREVIEW.MACROS.WELCOME_DESCRIPTION'),
    type: t('SIDEBAR.UPGRADE_PREVIEW.MACROS.REPLY'),
  },
  {
    id: 'order-number',
    title: t('SIDEBAR.UPGRADE_PREVIEW.MACROS.ORDER_TITLE'),
    description: t('SIDEBAR.UPGRADE_PREVIEW.MACROS.ORDER_DESCRIPTION'),
    type: t('SIDEBAR.UPGRADE_PREVIEW.MACROS.REPLY'),
  },
  {
    id: 'delivery-issue',
    title: t('SIDEBAR.UPGRADE_PREVIEW.MACROS.DELIVERY_TITLE'),
    description: t('SIDEBAR.UPGRADE_PREVIEW.MACROS.DELIVERY_DESCRIPTION'),
    type: t('SIDEBAR.UPGRADE_PREVIEW.MACROS.PRIVATE_NOTE'),
  },
]);

const goToBilling = () =>
  router.push({
    name: 'billing_settings_index',
    params: { accountId: getters.getCurrentAccountId.value },
  });

const folders = computed(() => {
  const set = new Set();
  records.value.forEach(item => {
    if (item.folder) set.add(item.folder);
  });
  return [...set].sort((a, b) => a.localeCompare(b));
});

const hasUncategorized = computed(() => records.value.some(r => !r.folder));

const folderOptions = computed(() => {
  const options = folders.value.map(folder => ({
    value: folder,
    label: folder,
  }));
  if (hasUncategorized.value) {
    options.push({
      value: '',
      label: t('MACROS.UNCATEGORIZED'),
    });
  }
  return options;
});

const searchRecords = (items, query) =>
  picoSearch(items, query, ['name', 'folder']);

const orderedRecords = computed(() =>
  [...records.value].sort((a, b) => {
    const folderA = (a.folder || '').trim();
    const folderB = (b.folder || '').trim();
    if (!folderA && folderB) return 1;
    if (folderA && !folderB) return -1;
    return (
      folderA.localeCompare(folderB) ||
      (a.name || '').localeCompare(b.name || '')
    );
  })
);

const deleteMessage = computed(() => ` ${selectedMacro.value.name}?`);

onMounted(() => {
  if (isUpgradeLocked.value) return;
  store.dispatch('macros/get');
  // They give their names to what each macro does.
  store.dispatch('labels/get');
  store.dispatch('teams/get');
  store.dispatch('agents/get');
});

const deleteMacro = async id => {
  try {
    await store.dispatch('macros/delete', id);
    useAlert(t('MACROS.DELETE.API.SUCCESS_MESSAGE'));
  } catch (error) {
    useAlert(t('MACROS.DELETE.API.ERROR_MESSAGE'));
  }
};

const openDeletePopup = response => {
  showDeleteConfirmationPopup.value = true;
  selectedMacro.value = response;
};

const openEditMacro = macro => {
  router.push({ name: 'macros_edit', params: { macroId: macro.id } });
};

const closeDeletePopup = () => {
  showDeleteConfirmationPopup.value = false;
};

const confirmDeletion = () => {
  closeDeletePopup();
  deleteMacro(selectedMacro.value.id);
};

const uniqueCopyName = (baseName, existingNames) => {
  const taken = new Set(existingNames);
  let candidate = `${baseName} (copy)`;
  let n = 2;
  while (taken.has(candidate)) {
    candidate = `${baseName} (copy ${n})`;
    n += 1;
  }
  return candidate;
};

const duplicateMacro = async macro => {
  duplicatingId.value = macro.id;
  try {
    const visibility =
      macro.visibility === 'global' && !isAdmin.value
        ? 'personal'
        : macro.visibility || 'personal';

    await store.dispatch('macros/create', {
      name: uniqueCopyName(
        macro.name,
        records.value.map(item => item.name)
      ),
      folder: macro.folder || '',
      visibility,
      actions: (macro.actions || []).map(({ action_name, action_params }) => ({
        action_name,
        action_params: action_params ?? [],
      })),
    });
    useAlert(t('MACROS.DUPLICATE.API.SUCCESS_MESSAGE'));
  } catch (error) {
    useAlert(t('MACROS.DUPLICATE.API.ERROR_MESSAGE'));
  } finally {
    duplicatingId.value = null;
  }
};
const descriptions = computed(
  () =>
    new Map(
      records.value.map(macro => [
        macro.id,
        describeMacroActions(macro.actions, {
          optionsFor: getMacroDropdownValues,
          t,
        }),
      ])
    )
);
const macroDescription = macro => descriptions.value.get(macro.id);
const macroAudience = macro => {
  if (macro.visibility === 'global') return t('MACROS.AUDIENCE.EVERYONE');
  const owner = macro.created_by;
  if (!owner || owner.id === currentUser.value?.id) {
    return t('MACROS.AUDIENCE.ONLY_YOU');
  }
  return owner.available_name || owner.name || owner.email;
};
const macroOwner = macro =>
  macro.visibility !== 'global' &&
  macro.created_by?.id !== currentUser.value?.id
    ? macro.created_by
    : null;
const macroSummaryLine = macro =>
  [macro.folder, macroAudience(macro)].filter(Boolean).join(' · ');
const canManageMacro = macro => isAdmin.value || macro.visibility !== 'global';
const columns = computed(() => [
  {
    priority: 'essential',
    minWidth: 14,
    maxWidth: 24,
    name: true,
    key: 'name',
    sortKey: 'name',
    label: t('MACROS.LIST.TABLE_HEADER.NAME'),
  },
  {
    priority: 'extra',
    minWidth: 14,
    maxWidth: 24,
    name: true,
    subtitle: true,
    key: 'actions',
    label: t('MACROS.LIST.TABLE_HEADER.WHAT_IT_DOES'),
    value: macroDescription,
  },
  {
    priority: 'useful',
    minWidth: 10,
    maxWidth: 16,
    name: true,
    subtitle: true,
    key: 'folder',
    filter: { value: row => row.folder || '', options: folderOptions.value },
    sortKey: 'folder',
    label: t('MACROS.LIST.TABLE_HEADER.FOLDER'),
  },
  {
    priority: 'extra',
    minWidth: 12,
    maxWidth: 18,
    name: true,
    subtitle: true,
    key: 'audience',
    filter: {
      options: [
        { value: 'mine', label: t('MACROS.FILTER_VISIBILITY.MINE') },
        { value: 'global', label: t('MACROS.FILTER_VISIBILITY.GLOBAL') },
      ],
      matches: (row, value) =>
        value === 'mine'
          ? row.created_by?.id === currentUser.value?.id
          : row.visibility === 'global',
    },
    sortKey: 'audience',
    label: t('MACROS.LIST.TABLE_HEADER.WHO_USES_IT'),

    value: macroAudience,
  },
]);
const getMacroActions = macro => [
  {
    action: 'edit',
    label: t(
      canManageMacro(macro) ? 'MACROS.EDIT.TOOLTIP' : 'MACROS.VIEW.TOOLTIP'
    ),
    icon: 'i-lucide-pencil',
  },
  {
    action: 'duplicate',
    label: t(
      duplicatingId.value === macro.id
        ? 'MACROS.DUPLICATE.PROGRESS'
        : 'MACROS.DUPLICATE.TOOLTIP'
    ),
    icon: 'i-lucide-copy',
    disabled: duplicatingId.value === macro.id,
  },
  ...(canManageMacro(macro)
    ? [
        {
          action: 'delete',
          label: t('MACROS.DELETE.TOOLTIP'),
          icon: 'i-lucide-trash',
        },
      ]
    : []),
];
const handleMacroAction = ({ row, action }) => {
  if (action === 'edit') openEditMacro(row);
  if (action === 'duplicate') duplicateMacro(row);
  if (action === 'delete') openDeletePopup(row);
};
</script>

<template>
  <EmptyStateLayout
    v-if="isUpgradeLocked"
    class="min-h-[calc(100vh-4rem)]"
    :title="t('SIDEBAR.UPGRADE_PREVIEW.MACROS.TITLE')"
    :subtitle="t('SIDEBAR.UPGRADE_PREVIEW.MACROS.DESCRIPTION')"
  >
    <template #empty-state-item>
      <div
        class="flex flex-col gap-3 p-px blur-[1px] opacity-40"
        aria-hidden="true"
      >
        <ListCard
          v-for="macro in upgradePreviewMacros"
          :key="macro.id"
          :title="macro.title"
          :subtitle="macro.description"
        >
          <template #avatar>
            <Avatar
              :name="t('SIDEBAR.UPGRADE_PREVIEW.MACROS.AUTHOR')"
              :size="40"
              rounded-full
            />
          </template>
          <template #chips>
            <InfoChip>{{ macro.type }}</InfoChip>
            <InfoChip>{{ t('SIDEBAR.UPGRADE_PREVIEW.MACROS.TEAM') }}</InfoChip>
          </template>
        </ListCard>
      </div>
    </template>
    <template #actions>
      <Button
        :label="t('SIDEBAR.UPGRADE_PREVIEW.UNLOCK')"
        intent="primary"
        size="lg"
        icon="i-lucide-crown"
        @click="goToBilling"
      />
    </template>
  </EmptyStateLayout>
  <SettingsLayout
    v-else
    :no-records-message="$t('MACROS.LIST.404')"
    :no-records-found="!records.length"
    :is-loading="uiFlags.isFetching"
    :loading-message="$t('MACROS.LOADING')"
    feature-name="macros"
  >
    <template #header>
      <BaseSettingsHeader
        :title="$t('MACROS.HEADER')"
        :description="$t('MACROS.DESCRIPTION')"
        :link-text="$t('MACROS.LEARN_MORE')"
        feature-name="macros"
      >
        <template #actions>
          <SettingsPresetLibrary
            area="macros"
            @activated="store.dispatch('macros/get')"
          />
          <router-link :to="{ name: 'macros_new' }">
            <SettingsHeaderAction :label="$t('MACROS.HEADER_BTN_TXT')" />
          </router-link>
        </template>
      </BaseSettingsHeader>
    </template>
    <template #loading>
      <CompactTable
        is-loading
        :label="$t('MACROS.HEADER')"
        :columns="columns"
      />
    </template>
    <template #body>
      <ListTable
        :label="$t('MACROS.HEADER')"
        :columns="columns"
        :rows="orderedRecords"
        :search="searchRecords"
        :search-placeholder="t('MACROS.SEARCH_PLACEHOLDER')"
        :count-label="count => t('MACROS.COUNT', { n: count })"
        :row-actions="getMacroActions"
        clickable
        @row-click="openEditMacro"
        @action="handleMacroAction"
      >
        <template #title-note="{ row }">
          <template v-if="duplicatingId === row.id">
            <span class="truncate text-n-slate-11">
              {{ $t('MACROS.DUPLICATE.PROGRESS') }}
            </span>
          </template>
        </template>
        <template #cell-audience="{ row }">
          <span class="flex min-w-0 items-center gap-2">
            <Avatar
              v-if="macroOwner(row)"
              :name="macroAudience(row)"
              :src="macroOwner(row).thumbnail"
              :size="20"
              rounded-full
            />
            <span class="truncate">{{ macroAudience(row) }}</span>
          </span>
        </template>
        <template #meta="{ row }">
          <span v-if="macroDescription(row)" class="block truncate">{{
            macroDescription(row)
          }}</span>
          <span class="flex min-w-0 items-center gap-1.5">
            <Avatar
              v-if="macroOwner(row)"
              :name="macroAudience(row)"
              :src="macroOwner(row).thumbnail"
              :size="16"
              rounded-full
            />
            <span class="truncate">{{ macroSummaryLine(row) }}</span>
          </span>
        </template>
      </ListTable>
      <woot-delete-modal
        v-model:show="showDeleteConfirmationPopup"
        :on-close="closeDeletePopup"
        :on-confirm="confirmDeletion"
        :title="$t('LABEL_MGMT.DELETE.CONFIRM.TITLE')"
        :message="$t('MACROS.DELETE.CONFIRM.MESSAGE')"
        :message-value="deleteMessage"
        :confirm-text="$t('MACROS.DELETE.CONFIRM.YES')"
        :reject-text="$t('MACROS.DELETE.CONFIRM.NO')"
      />
    </template>
  </SettingsLayout>
</template>
