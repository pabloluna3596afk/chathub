<script setup>
import { computed, onMounted, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore } from 'dashboard/composables/store';
import { useAccount } from 'dashboard/composables/useAccount';
import { useAlert } from 'dashboard/composables';
import BaseSettingsHeader from '../components/BaseSettingsHeader.vue';
import SettingsHeaderAction from '../components/SettingsHeaderAction.vue';
import SettingsLayout from '../SettingsLayout.vue';
import Switch from 'dashboard/components-next/switch/Switch.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import ListTable from 'dashboard/components-next/compact-table/ListTable.vue';
import BusinessRuleForm from 'dashboard/components-next/ConversationWorkflow/BusinessRuleForm.vue';
import PresetActivationCard from 'dashboard/components-next/ConversationWorkflow/PresetActivationCard.vue';
import BusinessRulesDryRunDialog from 'dashboard/components-next/ConversationWorkflow/BusinessRulesDryRunDialog.vue';
import {
  BUSINESS_RULE_PRESETS,
  emptyConfigForType,
  newRuleId,
  summarizeRule,
} from 'dashboard/components-next/ConversationWorkflow/businessRulesConstants';
import {
  findImpossibleAndErrors,
  formatBusinessRuleLintErrors,
} from 'dashboard/helper/businessRulesLint';

const { t } = useI18n();
const store = useStore();
const { currentAccount, updateAccount } = useAccount();

const saving = ref(false);
const rules = ref([]);
const dialogRef = ref(null);
const deleteDialogRef = ref(null);
const ruleToDelete = ref(null);
const formRule = ref(null);
const dialogMode = ref('create');
const showDryRun = ref(false);
const rulesPaused = ref(false);

onMounted(() => {
  store.dispatch('attributes/get');
  store.dispatch('labels/get');
  store.dispatch('inboxes/get');
});

watch(
  currentAccount,
  account => {
    rules.value = JSON.parse(
      JSON.stringify(account?.settings?.business_rules || [])
    );
    rulesPaused.value = Boolean(account?.settings?.business_rules_paused);
  },
  { immediate: true, deep: true }
);

const unusedPresets = computed(() =>
  BUSINESS_RULE_PRESETS.filter(
    preset => !rules.value.some(rule => rule.preset_id === preset.id)
  )
);

const hasLegacyRequiredAttributes = computed(() => {
  const legacy =
    currentAccount.value?.settings?.conversation_required_attributes || [];
  return Array.isArray(legacy) && legacy.length > 0;
});

const hasEnabledRules = computed(() =>
  rules.value.some(rule => rule.enabled !== false)
);

const typeLabel = type => t(`BUSINESS_RULES.TYPES.${type}`);

const alertLintErrors = (errors, nextRules) => {
  const message =
    formatBusinessRuleLintErrors(errors, t, nextRules) ||
    t('BUSINESS_RULES.SAVE_ERROR');
  useAlert(message);
};

const persist = async nextRules => {
  const clientErrors = findImpossibleAndErrors(nextRules);
  if (clientErrors.length) {
    alertLintErrors(clientErrors, nextRules);
    return false;
  }

  saving.value = true;
  try {
    await updateAccount({ business_rules: nextRules }, { silent: true });
    rules.value = JSON.parse(JSON.stringify(nextRules));
    useAlert(t('BUSINESS_RULES.SAVE_SUCCESS'));
    return true;
  } catch (e) {
    const apiErrors = e?.response?.data?.business_rule_errors;
    if (apiErrors?.length) {
      alertLintErrors(apiErrors, nextRules);
    } else {
      useAlert(t('BUSINESS_RULES.SAVE_ERROR'));
    }
    return false;
  } finally {
    saving.value = false;
  }
};

const persistPaused = async paused => {
  saving.value = true;
  try {
    await updateAccount({ business_rules_paused: paused }, { silent: true });
    rulesPaused.value = paused;
    useAlert(
      paused
        ? t('BUSINESS_RULES.PAUSE.ON_SUCCESS')
        : t('BUSINESS_RULES.PAUSE.OFF_SUCCESS')
    );
  } catch {
    useAlert(t('BUSINESS_RULES.SAVE_ERROR'));
    rulesPaused.value = Boolean(
      currentAccount.value?.settings?.business_rules_paused
    );
  } finally {
    saving.value = false;
  }
};

const openCreate = () => {
  dialogMode.value = 'create';
  formRule.value = {
    id: newRuleId(),
    name: '',
    type: 'require_attributes_on_status',
    enabled: false,
    preset_id: null,
    conditions: [],
    config: emptyConfigForType('require_attributes_on_status'),
  };
  dialogRef.value?.open();
};

const openEdit = rule => {
  dialogMode.value = 'edit';
  formRule.value = JSON.parse(JSON.stringify(rule));
  dialogRef.value?.open();
};

const closeDialog = () => {
  dialogRef.value?.close();
  formRule.value = null;
};

const saveFromDialog = async () => {
  if (!formRule.value?.name?.trim()) {
    useAlert(t('BUSINESS_RULES.NAME_REQUIRED'));
    return;
  }
  const payload = {
    ...formRule.value,
    name: formRule.value.name.trim(),
    conditions: Array.isArray(formRule.value.conditions)
      ? formRule.value.conditions
      : [],
    config: { ...(formRule.value.config || {}) },
  };
  let next;
  if (dialogMode.value === 'edit') {
    next = rules.value.map(rule => (rule.id === payload.id ? payload : rule));
  } else {
    next = [...rules.value, payload];
  }
  const ok = await persist(next);
  if (ok) closeDialog();
};

const activatePreset = async preset => {
  const rule = {
    id: newRuleId(),
    preset_id: preset.id,
    name: t(preset.nameKey),
    ...JSON.parse(JSON.stringify(preset.defaults)),
    enabled: false,
  };
  if (!rule.config) rule.config = emptyConfigForType(rule.type);
  if (!Array.isArray(rule.conditions)) rule.conditions = [];
  await persist([...rules.value, rule]);
};

const toggleEnabled = async (rule, enabled) => {
  const next = rules.value.map(item =>
    item.id === rule.id ? { ...item, enabled } : item
  );
  const ok = await persist(next);
  if (!ok) {
    // Force switch back via account watch / local reset
    rules.value = JSON.parse(
      JSON.stringify(currentAccount.value?.settings?.business_rules || [])
    );
  }
};

const removeRule = async () => {
  const ok = await persist(
    rules.value.filter(item => item.id !== ruleToDelete.value.id)
  );
  if (ok) deleteDialogRef.value.close();
};

const dialogTitle = computed(() =>
  dialogMode.value === 'edit'
    ? t('BUSINESS_RULES.EDIT_TITLE')
    : t('BUSINESS_RULES.CREATE_CUSTOM_TITLE')
);
const columns = computed(() => [
  {
    key: 'name',
    priority: 'essential',
    minWidth: 14,
    name: true,
    sortKey: 'name',
    label: t('BUSINESS_RULES.LIST.TABLE_HEADER.NAME'),
  },
  {
    key: 'type',
    priority: 'useful',
    minWidth: 14,
    maxWidth: 24,
    subtitle: true,
    filter: {
      options: [...new Set(rules.value.map(rule => rule.type))].map(value => ({
        value,
        label: typeLabel(value),
      })),
    },
    sortKey: 'type',
    label: t('BUSINESS_RULES.LIST.TABLE_HEADER.TYPE'),
    value: row => typeLabel(row.type),
    class: 'w-40',
  },
  {
    key: 'summary',
    sortKey: 'summary',
    priority: 'extra',
    minWidth: 16,
    maxWidth: 24,
    subtitle: true,
    label: t('BUSINESS_RULES.LIST.TABLE_HEADER.SUMMARY'),
    value: row => summarizeRule(row, t),
  },
  {
    key: 'enabled',
    sortKey: 'enabled',
    sortValue: row => row.enabled !== false,
    priority: 'essential',
    minWidth: 8,
    maxWidth: 12,
    filter: {
      value: row => row.enabled !== false,
      options: [
        { value: true, label: t('CHOICE_TOGGLE.YES') },
        { value: false, label: t('CHOICE_TOGGLE.NO') },
      ],
    },
    label: t('BUSINESS_RULES.LIST.TABLE_HEADER.ENABLED'),
    class: 'w-24',
  },
]);
const rowActions = () => [
  { action: 'edit', label: t('BUSINESS_RULES.EDIT'), icon: 'i-lucide-pencil' },
  {
    action: 'delete',
    label: t('BUSINESS_RULES.REMOVE'),
    icon: 'i-lucide-trash',
    disabled: saving.value,
  },
];
const handleAction = ({ row, action }) => {
  if (action === 'edit') openEdit(row);
  if (action === 'delete') {
    ruleToDelete.value = row;
    deleteDialogRef.value.open();
  }
};
</script>

<template>
  <SettingsLayout :no-records-found="false">
    <template #header>
      <BaseSettingsHeader
        :title="$t('BUSINESS_RULES.HEADER')"
        :description="$t('BUSINESS_RULES.DESCRIPTION')"
        feature-name="business-rules"
      >
        <template #actions>
          <SettingsHeaderAction
            :label="$t('BUSINESS_RULES.DRY_RUN.OPEN')"
            mobile-icon="i-lucide-flask-conical"
            faded
            slate
            @click="showDryRun = true"
          />
          <SettingsHeaderAction
            :label="$t('BUSINESS_RULES.CREATE_CUSTOM')"
            @click="openCreate"
          />
        </template>
      </BaseSettingsHeader>
    </template>

    <template #body>
      <div
        class="mb-4 flex flex-wrap items-center justify-between gap-3 rounded-lg border border-n-weak bg-n-solid-2 p-3"
      >
        <div>
          <p class="m-0 text-sm font-medium text-n-slate-12">
            {{ $t('BUSINESS_RULES.PAUSE.LABEL') }}
          </p>
          <p class="mb-0 mt-1 text-xs text-n-slate-11">
            {{ $t('BUSINESS_RULES.PAUSE.HELP') }}
          </p>
        </div>
        <Switch
          :model-value="rulesPaused"
          :disabled="saving"
          @update:model-value="persistPaused"
        />
      </div>

      <div
        v-if="hasEnabledRules && !rulesPaused"
        class="mb-4 rounded-lg border border-n-amber-5 bg-n-amber-2/40 p-3 text-sm text-n-slate-12"
      >
        {{ $t('BUSINESS_RULES.ENABLED_WARNING') }}
      </div>

      <div
        v-if="hasLegacyRequiredAttributes"
        class="mb-4 rounded-lg border border-n-amber-5 bg-n-amber-2/40 p-3 text-sm text-n-slate-12"
      >
        {{ $t('BUSINESS_RULES.LEGACY_BANNER') }}
      </div>

      <div
        v-if="unusedPresets.length"
        class="mb-6 flex flex-col gap-3 rounded-lg border border-n-weak bg-n-solid-2 p-4"
      >
        <div>
          <p class="m-0 font-medium text-n-slate-12">
            {{ $t('BUSINESS_RULES.PRESETS_TITLE') }}
          </p>
          <p class="mb-0 mt-1 text-sm text-n-slate-11">
            {{ $t('BUSINESS_RULES.PRESETS_HELP') }}
          </p>
        </div>
        <div class="flex flex-col gap-2">
          <PresetActivationCard
            v-for="preset in unusedPresets"
            :id="preset.id"
            :key="preset.id"
            :title="$t(preset.nameKey)"
            :description="
              preset.descriptionKey ? $t(preset.descriptionKey) : ''
            "
            :action-label="$t('BUSINESS_RULES.ACTIVATE_PRESET')"
            :loading="saving"
            @apply="activatePreset(preset)"
          />
        </div>
      </div>

      <ListTable
        :label="$t('BUSINESS_RULES.HEADER')"
        :columns="columns"
        :rows="rules"
        :count-label="count => t('BUSINESS_RULES.COUNT', count, { n: count })"
        :row-actions="rowActions"
        :empty-message="$t('BUSINESS_RULES.EMPTY')"
        @action="handleAction"
      >
        <template #meta="{ row }">
          {{ typeLabel(row.type) }} &middot; {{ summarizeRule(row, t) }}
        </template>
        <template #cell-enabled="{ row }">
          <Switch
            :model-value="row.enabled !== false"
            :disabled="saving"
            :aria-label="row.name"
            @update:model-value="toggleEnabled(row, $event)"
          />
        </template>
        <template #trailing="{ row }">
          <Switch
            :model-value="row.enabled !== false"
            :disabled="saving"
            :aria-label="row.name"
            @update:model-value="toggleEnabled(row, $event)"
          />
        </template>
      </ListTable>
    </template>

    <Dialog
      ref="dialogRef"
      type="edit"
      width="xl"
      overflow-y-auto
      :title="dialogTitle"
      :confirm-button-label="$t('BUSINESS_RULES.SAVE')"
      :cancel-button-label="$t('BUSINESS_RULES.CANCEL')"
      :is-loading="saving"
      @confirm="saveFromDialog"
      @close="formRule = null"
    >
      <BusinessRuleForm v-if="formRule" v-model="formRule" />
    </Dialog>

    <Dialog
      ref="deleteDialogRef"
      type="alert"
      :title="$t('BUSINESS_RULES.REMOVE')"
      :description="
        $t('BUSINESS_RULES.DELETE_CONFIRM', { name: ruleToDelete?.name })
      "
      :confirm-button-label="$t('BUSINESS_RULES.REMOVE')"
      :cancel-button-label="$t('BUSINESS_RULES.CANCEL')"
      :is-loading="saving"
      @confirm="removeRule"
      @close="ruleToDelete = null"
    />

    <BusinessRulesDryRunDialog v-model="showDryRun" />
  </SettingsLayout>
</template>
