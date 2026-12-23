<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAdmin } from 'dashboard/composables/useAdmin';
import { useAlert } from 'dashboard/composables';
import SettingsPresetsAPI from 'dashboard/api/settingsPresets';
import Button from 'next/button/Button.vue';
import Dialog from 'next/dialog/Dialog.vue';
import TabBar from 'next/tabbar/TabBar.vue';
import SearchInput from 'next/input/SearchInput.vue';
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
const searchQuery = ref('');
const loading = ref(false);
const saving = ref(false);
const error = ref('');
const groups = computed(() =>
  ['food', 'store', 'appointments', 'services'].map(id => ({
    id,
    label: t(`SETTINGS_PRESETS.GROUPS.${id}`),
  }))
);
const tabs = computed(() => [
  { key: '', label: t('SETTINGS_PRESETS.ALL_GROUPS') },
  ...groups.value.map(group => ({ key: group.id, label: group.label })),
]);
const activeTabIndex = computed(() =>
  tabs.value.findIndex(tab => tab.key === selectedGroup.value)
);
const groupOptions = computed(() =>
  items.value.filter(
    item => item.group === selectedGroup.value && !item.installed
  )
);
const allGroupSelected = computed(() =>
  groupOptions.value.every(item => selectedIds.value.includes(item.id))
);
const toggleGroup = () => {
  const ids = groupOptions.value.map(item => item.id);
  selectedIds.value = allGroupSelected.value
    ? selectedIds.value.filter(id => !ids.includes(id))
    : [...new Set([...selectedIds.value, ...ids])];
};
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
  searchQuery.value = '';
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
        class="whitespace-nowrap text-[0.8125rem] leading-4 text-crm-menu-text dark:text-crm-menu-text-dark"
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
        class="mb-3 flex min-w-0 flex-col gap-2 md:flex-row md:items-center"
      >
        <div class="min-w-0 overflow-x-auto md:shrink-0">
          <TabBar
            :tabs="tabs"
            :initial-active-tab="activeTabIndex"
            :tab-list-label="t('SETTINGS_PRESETS.GROUP_FILTER')"
            class="!h-7 min-w-max max-md:!h-11 [@media(hover:none)]:!h-11 [&>div.absolute]:!h-7 [&>div.absolute]:max-md:!h-11 [&>div.absolute]:[@media(hover:none)]:!h-11 [&_button]:!h-7 [&_button]:shrink-0 [&_button]:whitespace-nowrap [&_button]:!px-3.5 [&_button]:!py-1 [&_button]:!text-[0.8125rem] [&_button]:max-md:!h-11 [&_button]:[@media(hover:none)]:!h-11"
            @tab-changed="selectedGroup = $event.key"
          />
        </div>
        <SearchInput
          v-model="searchQuery"
          :placeholder="t('COMBOBOX.SEARCH_PLACEHOLDER')"
          :aria-label="t('COMBOBOX.SEARCH_PLACEHOLDER')"
          :custom-input-class="CRM_FIELD_CLASS"
          :disabled="saving"
          clearable
          size="sm"
          class="md:ms-auto md:max-w-60 [&_button]:max-md:!size-11 [&_button]:[@media(hover:none)]:!size-11"
        />
      </div>
      <Button
        v-if="!loading && selectedGroup && groupOptions.length"
        type="button"
        intent="tertiary"
        size="sm"
        class="mb-2"
        :class="CRM_BUTTON_CLASS"
        :disabled="saving"
        :label="
          allGroupSelected
            ? t('SETTINGS_PRESETS.CLEAR_SELECTION')
            : t('SETTINGS_PRESETS.SELECT_GROUP', { count: groupOptions.length })
        "
        @click="toggleGroup"
      />
      <PresetPicker
        v-if="!loading"
        crm-style
        :items="pickerItems"
        :groups="selectedGroup ? [] : groups"
        :search-query="searchQuery"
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
