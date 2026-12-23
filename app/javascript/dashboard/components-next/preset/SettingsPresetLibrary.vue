<script setup>
import { computed, ref, useId } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAdmin } from 'dashboard/composables/useAdmin';
import { useAlert } from 'dashboard/composables';
import SettingsPresetsAPI from 'dashboard/api/settingsPresets';
import Button from 'next/button/Button.vue';
import Dialog from 'next/dialog/Dialog.vue';
import PresetPicker from './PresetPicker.vue';
import PresetResourcePreview from './PresetResourcePreview.vue';
import SettingsPresetCard from './SettingsPresetCard.vue';
import { CRM_BUTTON_CLASS, CRM_FIELD_CLASS } from 'dashboard/helper/crmControl';
import { CRM_RAISED_SURFACE } from 'dashboard/helper/crmSurface';

const props = defineProps({
  area: { type: String, required: true },
});
const emit = defineEmits(['activated']);
const { t } = useI18n();
const { isAdmin } = useAdmin();
const dialog = ref(null);
const items = ref([]);
const selectedIds = ref([]);
const selectedGroup = ref('');
const groupFilterId = useId();
const loading = ref(false);
const saving = ref(false);
const error = ref('');
const groups = computed(() =>
  ['store', 'appointments', 'food', 'services'].map(id => ({
    id,
    label: t(`SETTINGS_PRESETS.GROUPS.${id}`),
  }))
);
const pickerItems = computed(() =>
  items.value
    .filter(item => !selectedGroup.value || item.group === selectedGroup.value)
    .map(item => ({
      ...item,
      disabled: item.installed || saving.value,
      actionLabel: item.installed
        ? t('SETTINGS_PRESETS.INSTALLED')
        : t(
            selectedIds.value.includes(item.id)
              ? 'SETTINGS_PRESETS.SELECTED'
              : 'SETTINGS_PRESETS.SELECT'
          ),
    }))
);
const selectedResources = computed(() => {
  const resources = items.value
    .filter(item => selectedIds.value.includes(item.id))
    .flatMap(item => item.resources);
  return [
    ...new Map(
      resources.map(resource => [`${resource.kind}:${resource.key}`, resource])
    ).values(),
  ];
});
const load = async () => {
  loading.value = true;
  error.value = '';
  try {
    const { data } = await SettingsPresetsAPI.get(props.area);
    items.value = data.items;
  } catch (err) {
    error.value = err.response?.data?.error || t('SETTINGS_PRESETS.ERROR');
  } finally {
    loading.value = false;
  }
};
const open = () => {
  selectedIds.value = [];
  selectedGroup.value = '';
  dialog.value.open();
  load();
};
const toggle = item => {
  selectedIds.value = selectedIds.value.includes(item.id)
    ? selectedIds.value.filter(id => id !== item.id)
    : [...selectedIds.value, item.id];
};
const activate = async () => {
  if (saving.value || !selectedIds.value.length) return;
  saving.value = true;
  error.value = '';
  try {
    await SettingsPresetsAPI.create({
      area: props.area,
      preset_ids: selectedIds.value,
    });
    emit('activated');
    useAlert(t('SETTINGS_PRESETS.SUCCESS'));
    dialog.value.close();
  } catch (err) {
    error.value = err.response?.data?.error || t('SETTINGS_PRESETS.SAVE_ERROR');
  } finally {
    saving.value = false;
  }
};
</script>

<template>
  <template v-if="isAdmin">
    <Button
      type="button"
      intent="secondary"
      size="sm"
      class="!text-crm-menu-strong dark:!text-crm-menu-strong-dark"
      :class="[CRM_BUTTON_CLASS, CRM_RAISED_SURFACE]"
      icon="i-lucide-library"
      :label="t('SETTINGS_PRESETS.OPEN')"
      @click="open"
    />
    <Dialog
      ref="dialog"
      width="3xl"
      body-scroll
      crm-style
      :title="t('SETTINGS_PRESETS.TITLE')"
      :description="t('SETTINGS_PRESETS.DESCRIPTION')"
      :is-loading="saving"
      :disable-confirm-button="loading || !selectedIds.length"
      :confirm-button-label="
        t('SETTINGS_PRESETS.ACTIVATE', { count: selectedIds.length })
      "
      @confirm="activate"
    >
      <p
        class="text-[0.8125rem] leading-4 text-crm-menu-text dark:text-crm-menu-text-dark"
      >
        {{ t('SETTINGS_PRESETS.SAFE') }}
      </p>
      <p
        v-if="loading"
        role="status"
        class="text-[0.8125rem] leading-4 text-crm-menu-text dark:text-crm-menu-text-dark"
      >
        {{ t('SETTINGS_PRESETS.LOADING') }}
      </p>
      <div v-if="error" role="alert" class="mb-4 space-y-2">
        <p class="text-sm text-n-ruby-11">{{ error }}</p>
        <Button
          v-if="!items.length"
          type="button"
          intent="secondary"
          size="sm"
          :class="[CRM_BUTTON_CLASS, CRM_RAISED_SURFACE]"
          :label="t('SETTINGS_PRESETS.RETRY')"
          @click="load"
        />
      </div>
      <div
        v-if="!loading"
        class="mb-3 grid gap-1 text-[0.8125rem] leading-4 text-crm-menu-text dark:text-crm-menu-text-dark"
      >
        <label
          :for="groupFilterId"
          class="m-0 text-[0.8125rem] font-normal leading-4"
        >
          <span>{{ t('SETTINGS_PRESETS.GROUP_FILTER') }}</span>
        </label>
        <select
          :id="groupFilterId"
          v-model="selectedGroup"
          :class="CRM_FIELD_CLASS"
          :disabled="saving"
        >
          <option value="">{{ t('SETTINGS_PRESETS.ALL_GROUPS') }}</option>
          <option v-for="group in groups" :key="group.id" :value="group.id">
            {{ group.label }}
          </option>
        </select>
      </div>
      <PresetPicker
        v-if="!loading"
        crm-style
        :items="pickerItems"
        :groups="groups"
        searchable
        @apply="toggle"
      >
        <template #card="{ item, apply }">
          <SettingsPresetCard
            :item="item"
            :area="area"
            :selected="selectedIds.includes(item.id)"
            @apply="apply"
          />
        </template>
      </PresetPicker>
      <details
        v-if="selectedResources.length"
        class="mt-4 space-y-2 border-t border-crm-menu-group-line pt-3 dark:border-crm-menu-group-line-dark"
      >
        <summary
          class="flex min-h-8 cursor-pointer items-center text-[0.8125rem] font-normal leading-4 text-crm-menu-strong dark:text-crm-menu-strong-dark max-md:min-h-11 [@media(hover:none)]:min-h-11"
        >
          {{
            t('SETTINGS_PRESETS.SELECTION_SUMMARY', {
              count: selectedIds.length,
            })
          }}
        </summary>
        <PresetResourcePreview
          v-for="resource in selectedResources"
          :key="`${resource.kind}:${resource.key}`"
          :resource="resource"
        />
      </details>
    </Dialog>
  </template>
</template>
