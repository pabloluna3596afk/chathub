<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAdmin } from 'dashboard/composables/useAdmin';
import { useAlert } from 'dashboard/composables';
import SettingsPresetsAPI from 'dashboard/api/settingsPresets';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import Button from 'next/button/Button.vue';
import Dialog from 'next/dialog/Dialog.vue';
import TabBar from 'next/tabbar/TabBar.vue';
import SearchInput from 'next/input/SearchInput.vue';
import PresetPicker from './PresetPicker.vue';
import PresetResourcePreview from './PresetResourcePreview.vue';
import SettingsPresetCard from './SettingsPresetCard.vue';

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
      icon="i-lucide-library"
      :label="t('SETTINGS_PRESETS.OPEN')"
      @click="open"
    />
    <Dialog
      ref="dialog"
      width="3xl"
      body-scroll
      :title="t('SETTINGS_PRESETS.TITLE')"
      :description="t('SETTINGS_PRESETS.DESCRIPTION')"
      :is-loading="saving"
      :disable-confirm-button="loading || !selectedIds.length"
      :confirm-button-label="
        t('SETTINGS_PRESETS.ACTIVATE', { count: selectedIds.length })
      "
      @confirm="activate"
    >
      <p class="whitespace-nowrap text-ctl text-n-ink-2">
        {{ t('SETTINGS_PRESETS.SAFE') }}
      </p>
      <p v-if="loading" role="status" class="text-ctl text-n-ink-2">
        {{ t('SETTINGS_PRESETS.LOADING') }}
      </p>
      <div v-if="error" role="alert" class="mb-4 space-y-2">
        <p class="text-sm text-n-ruby-11">{{ error }}</p>
        <Button
          v-if="!items.length"
          type="button"
          intent="secondary"
          size="sm"
          :label="t('SETTINGS_PRESETS.RETRY')"
          @click="load"
        />
      </div>
      <div
        v-if="!loading"
        class="mb-3 flex min-w-0 flex-col gap-2 md:flex-row md:items-center"
      >
        <div class="-m-0.5 min-w-0 overflow-x-auto p-0.5 md:shrink-0">
          <TabBar
            :tabs="tabs"
            :initial-active-tab="activeTabIndex"
            :tab-list-label="t('SETTINGS_PRESETS.GROUP_FILTER')"
            class="min-w-max [&>.w-px]:hidden"
            @tab-changed="selectedGroup = $event.key"
          />
        </div>
        <SearchInput
          v-model="searchQuery"
          :placeholder="t('COMBOBOX.SEARCH_PLACEHOLDER')"
          :aria-label="t('COMBOBOX.SEARCH_PLACEHOLDER')"
          :disabled="saving"
          clearable
          size="sm"
          class="md:ms-auto md:max-w-60"
        />
      </div>
      <Button
        v-if="!loading && selectedGroup && groupOptions.length"
        type="button"
        intent="tertiary"
        size="sm"
        class="mb-2"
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
        class="group mt-3 rounded-md bg-n-hover px-2.5"
      >
        <summary
          class="flex min-h-ctl cursor-pointer list-none items-center justify-between gap-2 text-ctl text-n-ink [&::-webkit-details-marker]:hidden"
        >
          {{
            t('SETTINGS_PRESETS.SELECTION_SUMMARY', {
              count: selectedIds.length,
            })
          }}
          <Icon
            icon="i-lucide-chevron-down"
            class="size-3 shrink-0 text-n-ink-2 transition-transform group-open:rotate-180"
          />
        </summary>
        <div class="grid gap-3 pb-2.5 pt-1">
          <PresetResourcePreview
            v-for="resource in selectedResources"
            :key="`${resource.kind}:${resource.key}`"
            :resource="resource"
          />
        </div>
      </details>
    </Dialog>
  </template>
</template>
