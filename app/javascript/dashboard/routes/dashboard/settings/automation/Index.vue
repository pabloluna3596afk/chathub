<script setup>
import { useAlert } from 'dashboard/composables';
import AddAutomationRule from './AddAutomationRule.vue';
import EditAutomationRule from './EditAutomationRule.vue';
import AttributeRequirementDialog from './AttributeRequirementDialog.vue';
import BaseSettingsHeader from '../components/BaseSettingsHeader.vue';
import SettingsLayout from '../SettingsLayout.vue';
import { computed, onMounted, ref, watch } from 'vue';
import { until } from '@vueuse/core';
import { useRouter } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { usePolicy } from 'dashboard/composables/usePolicy';
import { INSTALLATION_TYPES } from 'dashboard/constants/installationTypes';
import {
  useMapGetter,
  useStoreGetters,
  useStore,
} from 'dashboard/composables/store';
import { picoSearch } from 'shared/helpers/textSearch';
import AutomationRuleRow from './AutomationRuleRow.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import EmptyStateLayout from 'dashboard/components-next/EmptyStateLayout.vue';
import TabBar from 'dashboard/components-next/tabbar/TabBar.vue';
import {
  BaseTable,
  BaseTableCell,
  BaseTableRow,
} from 'dashboard/components-next/table';
import {
  TIME_RULE_PRESETS,
  CONTACT_RULE_PRESETS,
} from 'dashboard/components-next/ConversationWorkflow/businessRulesConstants';
import PresetActivationCard from 'dashboard/components-next/ConversationWorkflow/PresetActivationCard.vue';
import ContactRecipeDialog from 'dashboard/components-next/ConversationWorkflow/ContactRecipeDialog.vue';
import { DEFAULT_DELAY_MINUTES } from './constants';
import { replaceAttributeKey } from './presetAttributeSubstitution';
import { filterUnactivatedPresets } from './unactivatedPresets';
import { resolveSidebarUpgradeFeature } from 'dashboard/components-next/sidebar/sidebarUpgradeBadge';
import { useSessionListState } from 'dashboard/composables/useSessionListState';

const getters = useStoreGetters();
const store = useStore();
const router = useRouter();
const { t } = useI18n();
const { checkInstallationType } = usePolicy();
const confirmDialog = ref(null);

const loading = ref({});
const addDialogRef = ref(null);
const editDialogRef = ref(null);
const attributeRequirementDialogRef = ref(null);
const contactRecipeDialogRef = ref(null);
const showDeleteConfirmationPopup = ref(false);
const selectedAutomation = ref({});
const searchQuery = useSessionListState('automation.search');
const eventTypeTab = useSessionListState('automation.eventType', 'event');
const toggleModalTitle = ref(t('AUTOMATION.TOGGLE.ACTIVATION_TITLE'));
const toggleModalDescription = ref(
  t('AUTOMATION.TOGGLE.ACTIVATION_DESCRIPTION')
);

const records = computed(() => getters['automations/getAutomations'].value);

const unactivatedTimePresets = computed(() =>
  filterUnactivatedPresets(TIME_RULE_PRESETS, records.value)
);

const unactivatedContactPresets = computed(() =>
  filterUnactivatedPresets(CONTACT_RULE_PRESETS, records.value)
);

const openContactRecipeDialog = preset => {
  contactRecipeDialogRef.value?.open(preset);
};

const tabFilteredRecords = computed(() => {
  const all = records.value || [];
  if (eventTypeTab.value === 'time') {
    return all.filter(r => r.event_name === 'time_triggered');
  }
  return all.filter(r => r.event_name !== 'time_triggered');
});

const filteredRecords = computed(() => {
  const query = searchQuery.value.trim();
  if (!query) return tabFilteredRecords.value;
  return picoSearch(tabFilteredRecords.value, query, ['name', 'description']);
});

const uiFlags = computed(() => getters['automations/getUIFlags'].value);
const accountId = computed(() => getters.getCurrentAccountId.value);
const currentUser = useMapGetter('getCurrentUser');
const isUpgradeLocked = computed(
  () =>
    resolveSidebarUpgradeFeature('automation_list', {
      isFeatureEnabled: flag =>
        getters['accounts/isFeatureEnabledonAccount'].value(
          accountId.value,
          flag
        ),
      isSupportedInstallation:
        currentUser.value?.type !== 'SuperAdmin' &&
        checkInstallationType([INSTALLATION_TYPES.CLOUD]),
    }) !== ''
);
const upgradePreviewRows = computed(() => [
  {
    id: 'route-new-conversations',
    name: t('SIDEBAR.UPGRADE_PREVIEW.AUTOMATIONS.ROUTE_TITLE'),
    description: t('SIDEBAR.UPGRADE_PREVIEW.AUTOMATIONS.ROUTE_DESCRIPTION'),
  },
  {
    id: 'follow-up-unanswered',
    name: t('SIDEBAR.UPGRADE_PREVIEW.AUTOMATIONS.FOLLOW_UP_TITLE'),
    description: t('SIDEBAR.UPGRADE_PREVIEW.AUTOMATIONS.FOLLOW_UP_DESCRIPTION'),
  },
  {
    id: 'resolve-completed',
    name: t('SIDEBAR.UPGRADE_PREVIEW.AUTOMATIONS.RESOLVE_TITLE'),
    description: t('SIDEBAR.UPGRADE_PREVIEW.AUTOMATIONS.RESOLVE_DESCRIPTION'),
  },
]);

const upgradePreviewHeaders = computed(() => [
  t('AUTOMATION.LIST.TABLE_HEADER.NAME'),
  t('AUTOMATION.LIST.TABLE_HEADER.ACTIVE'),
  t('AUTOMATION.LIST.TABLE_HEADER.CREATED_ON'),
]);

const goToBilling = () =>
  router.push({
    name: 'billing_settings_index',
    params: { accountId: accountId.value },
  });
const accountUiFlags = useMapGetter('accounts/getUIFlags');

const isDelayedAutomationsEnabled = computed(() =>
  getters['accounts/isFeatureEnabledonAccount'].value(
    accountId.value,
    'delayed_automations'
  )
);

const instantRecords = computed(() =>
  filteredRecords.value.filter(automation => !automation.execution_delay)
);
const delayedRecords = computed(() =>
  filteredRecords.value.filter(automation => automation.execution_delay)
);

// Accounts that can't create delayed rules, and have none left over, just see the plain list.
const showTabs = computed(
  () =>
    isDelayedAutomationsEnabled.value ||
    records.value.some(automation => automation.execution_delay)
);

const runTypeTab = useSessionListState('automation.runType', 'instant');

const tabs = computed(() => [
  {
    key: 'instant',
    label: t('AUTOMATION.LIST.TABS.INSTANT'),
    count: instantRecords.value.length,
  },
  {
    key: 'delayed',
    label: t('AUTOMATION.LIST.TABS.DELAYED'),
    count: delayedRecords.value.length,
  },
]);

const activeTabIndex = computed(() =>
  tabs.value.findIndex(tab => tab.key === runTypeTab.value)
);

const visibleRecords = computed(() => {
  if (eventTypeTab.value === 'time' || !showTabs.value) {
    return filteredRecords.value;
  }
  return runTypeTab.value === 'delayed'
    ? delayedRecords.value
    : instantRecords.value;
});

const noDataMessage = computed(() => {
  if (searchQuery.value) return t('AUTOMATION.NO_RESULTS');
  return showTabs.value && runTypeTab.value === 'delayed'
    ? t('AUTOMATION.LIST.404_DELAYED')
    : t('AUTOMATION.LIST.404');
});

const onTabChanged = tab => {
  runTypeTab.value = tab.key;
};

const eventTypeTabs = computed(() => [
  { key: 'event', label: t('AUTOMATION.TAB_EVENT') },
  { key: 'time', label: t('AUTOMATION.TAB_TIME') },
]);

const activeEventTypeTabIndex = computed(() =>
  eventTypeTabs.value.findIndex(tab => tab.key === eventTypeTab.value)
);

const onEventTypeTabChanged = tab => {
  eventTypeTab.value = tab.key;
};

const deleteConfirmText = computed(
  () => `${t('AUTOMATION.DELETE.CONFIRM.YES')} ${selectedAutomation.value.name}`
);

const deleteRejectText = computed(
  () => `${t('AUTOMATION.DELETE.CONFIRM.NO')} ${selectedAutomation.value.name}`
);

const deleteMessage = computed(() => ` ${selectedAutomation.value.name}?`);

const isSLAEnabled = computed(() =>
  getters['accounts/isFeatureEnabledonAccount'].value(accountId.value, 'sla')
);

let slaFetchPromise;

// Account feature flags may load after this page mounts, so watch the SLA flag
// to ensure its options are fetched after a hard refresh.
watch(
  isSLAEnabled,
  isEnabled => {
    if (isEnabled && !isUpgradeLocked.value) {
      slaFetchPromise = store.dispatch('sla/get');
    }
  },
  { immediate: true }
);

const showDelayDisabledBanner = computed(
  () =>
    !isDelayedAutomationsEnabled.value &&
    records.value.some(automation => automation.execution_delay)
);

onMounted(() => {
  if (isUpgradeLocked.value) return;

  store.dispatch('inboxes/get');
  store.dispatch('agents/get');
  store.dispatch('contacts/get');
  store.dispatch('teams/get');
  store.dispatch('labels/get');
  store.dispatch('campaigns/get');
  store.dispatch('automations/get');
  store.dispatch('attributes/get');
  store.dispatch('macros/get');
  store.dispatch('flows/get');
});

const openAddPopup = () => {
  const startsWithWait =
    isDelayedAutomationsEnabled.value && runTypeTab.value === 'delayed';
  addDialogRef.value?.open(startsWithWait ? DEFAULT_DELAY_MINUTES : null);
};
const hideAddPopup = () => {
  addDialogRef.value?.close();
};

// One dialog instance is reused per requirement, so requirements must resolve
// one at a time regardless of style rules — a second concurrent .resolve()
// call would overwrite the first's pending state on the same dialog.
// Returns null as soon as one step is cancelled, so activation aborts
// cleanly instead of creating a half-wired rule.
const resolveNextAttribute = async (requirements, resolvedKeys) => {
  if (!requirements.length) return resolvedKeys;
  const [requirement, ...rest] = requirements;
  const resolvedKey = await attributeRequirementDialogRef.value?.resolve({
    attributeKey: requirement.attributeKey,
    attributeDisplayName: t(requirement.attributeDisplayNameKey),
    attributeModel: requirement.attributeModel,
    attributeDisplayType: requirement.attributeDisplayType,
    category: requirement.categoryKey ? t(requirement.categoryKey) : '',
  });
  if (!resolvedKey) return null;
  return resolveNextAttribute(rest, {
    ...resolvedKeys,
    [requirement.attributeKey]: resolvedKey,
  });
};

const resolveRequiredAttributes = preset =>
  resolveNextAttribute(preset.requiresAttributes || [], {});

const activateTimePreset = async preset => {
  const resolvedKeys = await resolveRequiredAttributes(preset);
  if (preset.requiresAttributes?.length && !resolvedKeys) return;

  try {
    const schedule = { ...(preset.defaults.schedule || {}) };
    let conditions = preset.defaults.conditions;
    // Blank schedule attribute_key still creates the rule; default to open
    // so the preset is useful before the agent fills the CA key.
    if (!conditions?.length && !schedule.attribute_key) {
      conditions = [
        {
          attribute_key: 'status',
          filter_operator: 'equal_to',
          values: ['open'],
          query_operator: null,
          custom_attribute_type: '',
        },
      ];
    }
    const actions = structuredClone(preset.defaults.actions || []);
    Object.entries(resolvedKeys || {}).forEach(([oldKey, newKey]) => {
      if (oldKey === newKey) return;
      replaceAttributeKey(schedule, oldKey, newKey);
      replaceAttributeKey(conditions, oldKey, newKey);
      replaceAttributeKey(actions, oldKey, newKey);
    });
    const payload = {
      name: t(preset.nameKey),
      description: t(preset.descriptionKey),
      event_name: 'time_triggered',
      active: true,
      conditions: conditions || [],
      actions,
      schedule,
      preset_id: preset.id,
    };
    await store.dispatch('automations/create', payload);
    useAlert(t('AUTOMATION.ADD.API.SUCCESS_MESSAGE'));
    eventTypeTab.value = 'time';
  } catch (error) {
    useAlert(t('AUTOMATION.ADD.API.ERROR_MESSAGE'));
  }
};

const openEditPopup = async response => {
  selectedAutomation.value = JSON.parse(JSON.stringify(response));
  await until(() => accountUiFlags.value.isFetchingItem).toBe(false);
  if (isSLAEnabled.value) {
    slaFetchPromise ||= store.dispatch('sla/get');
    await slaFetchPromise;
  }
  editDialogRef.value?.open(response);
};
const hideEditPopup = () => {
  editDialogRef.value?.close();
};

const openDeletePopup = response => {
  showDeleteConfirmationPopup.value = true;
  selectedAutomation.value = response;
};
const closeDeletePopup = () => {
  showDeleteConfirmationPopup.value = false;
};

const deleteAutomation = async id => {
  try {
    await store.dispatch('automations/delete', id);
    useAlert(t('AUTOMATION.DELETE.API.SUCCESS_MESSAGE'));
  } catch (error) {
    useAlert(t('AUTOMATION.DELETE.API.ERROR_MESSAGE'));
  } finally {
    loading.value[selectedAutomation.value.id] = false;
  }
};
const confirmDeletion = () => {
  loading.value[selectedAutomation.value.id] = true;
  closeDeletePopup();
  deleteAutomation(selectedAutomation.value.id);
};
const cloneAutomation = async ({ id }) => {
  try {
    await store.dispatch('automations/clone', id);
    useAlert(t('AUTOMATION.CLONE.API.SUCCESS_MESSAGE'));
    store.dispatch('automations/get');
  } catch (error) {
    useAlert(t('AUTOMATION.CLONE.API.ERROR_MESSAGE'));
  } finally {
    loading.value[selectedAutomation.value.id] = false;
  }
};

const submitAutomation = async (payload, mode) => {
  const dialogRef = mode === 'edit' ? editDialogRef : addDialogRef;
  try {
    const action =
      mode === 'edit' ? 'automations/update' : 'automations/create';
    const successMessage =
      mode === 'edit'
        ? t('AUTOMATION.EDIT.API.SUCCESS_MESSAGE')
        : t('AUTOMATION.ADD.API.SUCCESS_MESSAGE');
    const saved = await store.dispatch(action, payload);
    useAlert(successMessage);

    // Conflicts with other rules don't block the save, so surface them after
    // it succeeded rather than swallowing them.
    const warnings = saved?.automation_rule_warnings || [];
    warnings.forEach(warning => {
      // One alert per conflict, with the detail — a bare count tells the user
      // nothing about which rule fights this one.
      const key = `AUTOMATION.LINT.${String(warning.code || '').toUpperCase()}`;
      const meta = { ...(warning.meta || {}) };
      if (meta.action_name) {
        // Show the dropdown label, not the raw identifier the server sends.
        const actionKey = `AUTOMATION.ACTIONS.${String(meta.action_name).toUpperCase()}`;
        const actionLabel = t(actionKey);
        meta.action_name =
          actionLabel === actionKey ? meta.action_name : actionLabel;
      }
      const detail = t(key, meta);
      useAlert(detail === key ? warning.code : detail);
    });

    hideAddPopup();
    hideEditPopup();
  } catch (error) {
    // The server linter rejects rules that could never fire. Show exactly what
    // it found, inline in the form, instead of a toast with the generic message.
    const lintErrors = error?.response?.data?.automation_rule_errors;
    if (lintErrors?.length) {
      dialogRef.value?.setLintFindings({
        errors: lintErrors,
        warnings: error?.response?.data?.automation_rule_warnings || [],
      });
      return;
    }
    const fallbackMessage =
      mode === 'edit'
        ? t('AUTOMATION.EDIT.API.ERROR_MESSAGE')
        : t('AUTOMATION.ADD.API.ERROR_MESSAGE');
    useAlert(error?.response?.data?.error || fallbackMessage);
  }
};
const toggleAutomation = async ({ id, name, status }) => {
  try {
    if (status) {
      toggleModalTitle.value = t('AUTOMATION.TOGGLE.DEACTIVATION_TITLE');
      toggleModalDescription.value = t(
        'AUTOMATION.TOGGLE.DEACTIVATION_DESCRIPTION',
        {
          automationName: name,
        }
      );
    } else {
      toggleModalTitle.value = t('AUTOMATION.TOGGLE.ACTIVATION_TITLE');
      toggleModalDescription.value = t(
        'AUTOMATION.TOGGLE.ACTIVATION_DESCRIPTION',
        {
          automationName: name,
        }
      );
    }

    const ok = await confirmDialog.value.showConfirmation();
    if (ok) {
      await store.dispatch('automations/update', {
        id: id,
        active: !status,
      });
      const message = status
        ? t('AUTOMATION.TOGGLE.DEACTIVATION_SUCCESFUL')
        : t('AUTOMATION.TOGGLE.ACTIVATION_SUCCESFUL');
      useAlert(message);
    }
  } catch (error) {
    useAlert(t('AUTOMATION.EDIT.API.ERROR_MESSAGE'));
  }
};

const tableHeaders = computed(() => {
  return [
    t('AUTOMATION.LIST.TABLE_HEADER.NAME'),
    t('AUTOMATION.LIST.TABLE_HEADER.ACTIVE'),
    t('AUTOMATION.LIST.TABLE_HEADER.CREATED_ON'),
    t('AUTOMATION.LIST.TABLE_HEADER.ACTIONS'),
  ];
});
</script>

<template>
  <EmptyStateLayout
    v-if="isUpgradeLocked"
    class="min-h-[calc(100vh-4rem)]"
    :title="t('SIDEBAR.UPGRADE_PREVIEW.AUTOMATIONS.TITLE')"
    :subtitle="t('SIDEBAR.UPGRADE_PREVIEW.AUTOMATIONS.DESCRIPTION')"
  >
    <template #empty-state-item>
      <BaseTable
        :headers="upgradePreviewHeaders"
        :items="upgradePreviewRows"
        :header-classes="[
          'w-full',
          'hidden md:table-cell',
          'hidden md:table-cell',
        ]"
      >
        <template #row="{ items }">
          <BaseTableRow v-for="rule in items" :key="rule.id" :item="rule">
            <template #default>
              <BaseTableCell class="w-full max-w-0">
                <div class="flex min-w-0 flex-col gap-1 blur-[1px] opacity-40">
                  <span class="truncate text-body-main text-n-slate-12">
                    {{ rule.name }}
                  </span>
                  <span class="truncate text-sm text-n-slate-11">
                    {{ rule.description }}
                  </span>
                </div>
              </BaseTableCell>
              <BaseTableCell class="hidden md:table-cell">
                <span class="inline-flex items-center gap-2 whitespace-nowrap">
                  <span class="size-2 rounded-full bg-n-teal-9" />
                  {{ t('SIDEBAR.UPGRADE_PREVIEW.ACTIVE') }}
                </span>
              </BaseTableCell>
              <BaseTableCell class="hidden md:table-cell">
                {{ t('SIDEBAR.UPGRADE_PREVIEW.RECENTLY_UPDATED') }}
              </BaseTableCell>
            </template>
          </BaseTableRow>
        </template>
      </BaseTable>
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
    :is-loading="uiFlags.isFetching"
    :loading-message="$t('AUTOMATION.LOADING')"
  >
    <template #header>
      <BaseSettingsHeader
        v-model:search-query="searchQuery"
        :title="$t('AUTOMATION.HEADER')"
        :description="$t('AUTOMATION.DESCRIPTION')"
        :link-text="$t('AUTOMATION.LEARN_MORE')"
        :search-placeholder="$t('AUTOMATION.SEARCH_PLACEHOLDER')"
        feature-name="automation"
      >
        <template v-if="showTabs && eventTypeTab === 'event'" #tabs>
          <TabBar
            size="md"
            :tabs="tabs"
            :initial-active-tab="activeTabIndex"
            @tab-changed="onTabChanged"
          />
        </template>
        <template v-if="visibleRecords.length" #count>
          <span class="text-body-main text-n-slate-11">
            {{ $t('AUTOMATION.COUNT', { n: visibleRecords.length }) }}
          </span>
        </template>
        <template #actions>
          <Button
            :label="$t('AUTOMATION.HEADER_BTN_TXT')"
            size="sm"
            @click="openAddPopup"
          />
        </template>
      </BaseSettingsHeader>
    </template>
    <template #body>
      <div
        v-if="showDelayDisabledBanner"
        class="px-4 py-3 mb-4 text-sm rounded-lg bg-n-amber-3 text-n-amber-12"
      >
        {{ $t('AUTOMATION.LIST.DELAY_DISABLED_BANNER') }}
      </div>
      <div class="mb-4">
        <TabBar
          :tabs="eventTypeTabs"
          :initial-active-tab="activeEventTypeTabIndex"
          @tab-changed="onEventTypeTabChanged"
        />
      </div>

      <div
        v-if="eventTypeTab === 'time' && unactivatedTimePresets.length"
        class="flex flex-col gap-2 mb-4 rounded-lg border border-n-weak bg-n-solid-2 p-3"
      >
        <p class="m-0 text-xs font-medium uppercase text-n-slate-11">
          {{ $t('AUTOMATION.TIME_PRESETS_TITLE') }}
        </p>
        <div class="flex flex-col gap-2">
          <PresetActivationCard
            v-for="preset in unactivatedTimePresets"
            :id="preset.id"
            :key="preset.id"
            :title="$t(preset.nameKey)"
            :description="
              preset.descriptionKey ? $t(preset.descriptionKey) : ''
            "
            :action-label="$t('BUSINESS_RULES.ACTIVATE_PRESET')"
            @apply="activateTimePreset(preset)"
          />
        </div>
      </div>

      <div
        v-if="eventTypeTab === 'time' && unactivatedContactPresets.length"
        class="flex flex-col gap-2 mb-4 rounded-lg border border-n-weak bg-n-solid-2 p-3"
      >
        <p class="m-0 text-xs font-medium uppercase text-n-slate-11">
          {{ $t('BUSINESS_RULES.CONTACT_PRESETS.SECTION_TITLE') }}
        </p>
        <div class="flex flex-col gap-2">
          <PresetActivationCard
            v-for="preset in unactivatedContactPresets"
            :id="preset.id"
            :key="preset.id"
            :title="$t(preset.nameKey)"
            :description="
              preset.descriptionKey ? $t(preset.descriptionKey) : ''
            "
            :action-label="$t('BUSINESS_RULES.ACTIVATE_PRESET')"
            @apply="openContactRecipeDialog(preset)"
          />
        </div>
      </div>

      <BaseTable
        :headers="tableHeaders"
        :items="visibleRecords"
        :no-data-message="noDataMessage"
      >
        <template #row="{ items }">
          <AutomationRuleRow
            v-for="automation in items"
            :key="automation.id"
            :automation="automation"
            :loading="loading[automation.id]"
            @clone="cloneAutomation"
            @toggle="toggleAutomation"
            @edit="openEditPopup"
            @delete="openDeletePopup"
          />
        </template>
      </BaseTable>
    </template>

    <AddAutomationRule ref="addDialogRef" @save-automation="submitAutomation" />

    <AttributeRequirementDialog ref="attributeRequirementDialogRef" />
    <ContactRecipeDialog ref="contactRecipeDialogRef" />

    <woot-delete-modal
      v-model:show="showDeleteConfirmationPopup"
      :on-close="closeDeletePopup"
      :on-confirm="confirmDeletion"
      :title="$t('LABEL_MGMT.DELETE.CONFIRM.TITLE')"
      :message="$t('AUTOMATION.DELETE.CONFIRM.MESSAGE')"
      :message-value="deleteMessage"
      :confirm-text="deleteConfirmText"
      :reject-text="deleteRejectText"
    />

    <EditAutomationRule
      ref="editDialogRef"
      :selected-response="selectedAutomation"
      @save-automation="submitAutomation"
    />
    <woot-confirm-modal
      ref="confirmDialog"
      :title="toggleModalTitle"
      :description="toggleModalDescription"
    />
  </SettingsLayout>
</template>
