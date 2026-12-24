<script setup>
import SettingsPresetLibrary from 'dashboard/components-next/preset/SettingsPresetLibrary.vue';
import { useAlert } from 'dashboard/composables';
import { picoSearch } from '@chatwoot/pico-search';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';
import BaseSettingsHeader from '../components/BaseSettingsHeader.vue';
import SettingsFilterDropdown from '../components/SettingsFilterDropdown.vue';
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
const searchQuery = ref('');
const visibilityFilter = ref('all');
const selectedFolder = ref('all');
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

const visibilityOptions = computed(() => [
  { value: 'all', label: t('MACROS.FILTER_VISIBILITY.ALL') },
  { value: 'mine', label: t('MACROS.FILTER_VISIBILITY.MINE') },
  { value: 'global', label: t('MACROS.FILTER_VISIBILITY.GLOBAL') },
]);

const folderOptions = computed(() => {
  const options = [
    { value: 'all', label: t('MACROS.ALL_FOLDERS') },
    ...folders.value.map(folder => ({ value: folder, label: folder })),
  ];
  if (hasUncategorized.value) {
    options.push({
      value: '',
      label: t('MACROS.UNCATEGORIZED'),
    });
  }
  return options;
});

const visibilityFilteredRecords = computed(() => {
  const userId = currentUser.value?.id;
  if (visibilityFilter.value === 'mine') {
    return records.value.filter(item => item.created_by_id === userId);
  }
  if (visibilityFilter.value === 'global') {
    return records.value.filter(item => item.visibility === 'global');
  }
  return records.value;
});

const folderFilteredRecords = computed(() => {
  if (selectedFolder.value === 'all') return visibilityFilteredRecords.value;
  if (selectedFolder.value === '') {
    return visibilityFilteredRecords.value.filter(item => !item.folder);
  }
  return visibilityFilteredRecords.value.filter(
    item => item.folder === selectedFolder.value
  );
});

const filteredRecords = computed(() => {
  const query = searchQuery.value.trim();
  const base = folderFilteredRecords.value;
  if (!query) return base;
  return picoSearch(base, query, ['name', 'folder']);
});

const sortedRecords = computed(() => {
  return [...filteredRecords.value].sort((a, b) => {
    const folderA = (a.folder || '').trim();
    const folderB = (b.folder || '').trim();
    if (!folderA && folderB) return 1;
    if (folderA && !folderB) return -1;
    const folderCompare = folderA.localeCompare(folderB);
    if (folderCompare !== 0) return folderCompare;
    return (a.name || '').localeCompare(b.name || '');
  });
});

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
const macroSummaryLine = macro =>
  [macro.folder, macroAudience(macro)].filter(Boolean).join(' · ');
const canManageMacro = macro => isAdmin.value || macro.visibility !== 'global';
const columns = computed(() => [
  {
    key: 'name',
    label: t('MACROS.LIST.TABLE_HEADER.NAME'),
    class: 'w-1/4 lg:w-[21%]',
  },
  {
    key: 'actions',
    label: t('MACROS.LIST.TABLE_HEADER.WHAT_IT_DOES'),
    value: macroDescription,
  },
  {
    key: 'folder',
    label: t('MACROS.LIST.TABLE_HEADER.FOLDER'),
    class: 'w-[13%]',
  },
  {
    key: 'audience',
    label: t('MACROS.LIST.TABLE_HEADER.WHO_USES_IT'),
    class: 'w-32 lg:w-40',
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
        v-model:search-query="searchQuery"
        :title="$t('MACROS.HEADER')"
        :description="$t('MACROS.DESCRIPTION')"
        :link-text="$t('MACROS.LEARN_MORE')"
        :search-placeholder="$t('MACROS.SEARCH_PLACEHOLDER')"
        feature-name="macros"
      >
        <template v-if="records.length" #tabs>
          <SettingsFilterDropdown
            v-model="visibilityFilter"
            :options="visibilityOptions"
            icon="i-lucide-eye"
            action-key="visibility"
          />
          <SettingsFilterDropdown
            v-if="folders.length || hasUncategorized"
            v-model="selectedFolder"
            :options="folderOptions"
            icon="i-lucide-tags"
            action-key="folder"
          />
        </template>
        <template v-if="filteredRecords.length" #count>
          <span class="text-body-main text-n-slate-11">
            {{ $t('MACROS.COUNT', { n: filteredRecords.length }) }}
          </span>
        </template>
        <template #actions>
          <SettingsPresetLibrary
            area="macros"
            @activated="store.dispatch('macros/get')"
          />
          <router-link :to="{ name: 'macros_new' }">
            <Button :label="$t('MACROS.HEADER_BTN_TXT')" size="sm" />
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
      <div
        v-if="!filteredRecords.length"
        class="flex items-center justify-center p-8"
      >
        <span class="text-base text-n-slate-11">
          {{
            searchQuery ||
            visibilityFilter !== 'all' ||
            selectedFolder !== 'all'
              ? $t('MACROS.NO_RESULTS')
              : $t('MACROS.LIST.404')
          }}
        </span>
      </div>
      <CompactTable
        v-else
        :label="$t('MACROS.HEADER')"
        :columns="columns"
        :rows="sortedRecords"
        :row-actions="getMacroActions"
        clickable
        @row-click="openEditMacro"
        @action="handleMacroAction"
      >
        <template #title-note="{ row }">
          <span
            v-if="duplicatingId === row.id"
            class="truncate text-n-slate-11"
            >{{ $t('MACROS.DUPLICATE.PROGRESS') }}</span
          >
        </template>
        <template #meta="{ row }">
          <span v-if="macroDescription(row)" class="block truncate">{{
            macroDescription(row)
          }}</span>
          <span class="block truncate">{{ macroSummaryLine(row) }}</span>
        </template>
      </CompactTable>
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
