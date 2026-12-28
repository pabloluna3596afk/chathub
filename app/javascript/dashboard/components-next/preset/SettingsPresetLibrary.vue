<script setup>
import { computed, nextTick, ref } from 'vue';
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
import { resourceName } from './presetFields';
import SettingsHeaderAction from 'dashboard/routes/dashboard/settings/components/SettingsHeaderAction.vue';
import SettingsPresetCard from './SettingsPresetCard.vue';
import { includesText } from 'shared/helpers/textSearch';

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
const selectedTarget = ref('contact');
const isLabels = computed(() => props.area === 'labels');
const targetTabs = computed(() =>
  ['contact', 'conversation'].map(key => ({
    key,
    label: t(`SETTINGS_PRESETS.LABEL_TARGETS.${key}`),
  }))
);
const otherTarget = computed(() =>
  selectedTarget.value === 'contact' ? 'conversation' : 'contact'
);
const targetItems = computed(() =>
  items.value.filter(
    item => !isLabels.value || item.target === selectedTarget.value
  )
);
const searchQuery = ref('');
const loading = ref(false);
const saving = ref(false);
const error = ref('');
const loadFailed = ref(false);
const groups = computed(() =>
  ['general', 'food', 'store', 'appointments', 'services']
    .filter(
      id =>
        id !== 'general' || targetItems.value.some(item => item.group === id)
    )
    .map(id => ({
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
const itemName = item => item.display_name || item.title;
const matchesFilters = item => {
  const query = searchQuery.value.trim();
  return (
    (!selectedGroup.value || item.group === selectedGroup.value) &&
    (!query ||
      [itemName(item), item.title, item.description].some(value =>
        includesText(value, query)
      ))
  );
};
const visibleItems = computed(() => targetItems.value.filter(matchesFilters));
const hasOtherTargetResults = computed(
  () =>
    isLabels.value &&
    searchQuery.value.trim() &&
    !visibleItems.value.length &&
    items.value.some(
      item => item.target === otherTarget.value && matchesFilters(item)
    )
);
const groupOptions = computed(() =>
  visibleItems.value.filter(item => !item.installed)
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
  visibleItems.value.map(item => ({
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
// «Se creará» and the type are said once per type; names that already exist go apart.
const summarySections = computed(() => {
  const kinds = [...new Set(selectedResources.value.map(r => r.kind))];
  return kinds.map(kind => {
    const ofKind = selectedResources.value.filter(r => r.kind === kind);
    return {
      kind,
      created: ofKind.filter(r => !r.exists).map(resourceName),
      reused: ofKind.filter(r => r.exists).map(resourceName),
    };
  });
});
const summary = ref(null);
const onSummaryToggle = event => {
  if (!event.target.open) return;
  nextTick(() => summary.value?.scrollIntoView?.({ block: 'nearest' }));
};
const load = async () => {
  loading.value = true;
  error.value = '';
  loadFailed.value = false;
  try {
    const { data } = await SettingsPresetsAPI.get(props.area);
    items.value = data.items;
  } catch (err) {
    loadFailed.value = true;
    error.value = err.response?.data?.error || t('SETTINGS_PRESETS.ERROR');
  } finally {
    loading.value = false;
  }
};
const open = () => {
  selectedIds.value = [];
  selectedTarget.value = 'contact';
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
    <SettingsHeaderAction
      intent="secondary"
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
      <p class="mb-3 text-ctl text-n-ink-2">
        {{ t('SETTINGS_PRESETS.SAFE') }}
      </p>
      <p v-if="loading" role="status" class="text-ctl text-n-ink-2">
        {{ t('SETTINGS_PRESETS.LOADING') }}
      </p>
      <div v-if="error" role="alert" class="mb-4 space-y-2">
        <p class="text-sm text-n-ruby-11">{{ error }}</p>
        <Button
          v-if="loadFailed"
          type="button"
          intent="secondary"
          size="sm"
          :label="t('SETTINGS_PRESETS.RETRY')"
          @click="load"
        />
      </div>
      <div
        v-if="isLabels && !loading"
        class="mb-3 flex flex-wrap items-center gap-x-3 gap-y-1.5"
      >
        <TabBar
          :tabs="targetTabs"
          :initial-active-tab="selectedTarget === 'contact' ? 0 : 1"
          :tab-list-label="t('SETTINGS_PRESETS.LABEL_TARGET')"
          class="shrink-0"
          size="md"
          @tab-changed="selectedTarget = $event.key"
        />
        <p class="min-w-0 text-ctl text-n-ink-2">
          {{ t(`SETTINGS_PRESETS.LABEL_TARGET_HELP.${selectedTarget}`) }}
        </p>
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
            class="min-w-max"
            size="md"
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
        justify="start"
        class="mb-2 !px-2.5"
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
      <div v-if="hasOtherTargetResults" class="mt-3 grid gap-1.5" role="status">
        <p class="text-ctl text-n-ink-2">
          {{ t('SETTINGS_PRESETS.OTHER_TARGET_RESULTS') }}
        </p>
        <Button
          intent="link"
          size="sm"
          justify="start"
          :label="
            t('SETTINGS_PRESETS.SHOW_OTHER_TARGET', {
              target: t(`SETTINGS_PRESETS.LABEL_TARGETS.${otherTarget}`),
            })
          "
          @click="selectedTarget = otherTarget"
        />
      </div>
      <details
        v-if="selectedResources.length"
        class="group mt-3 rounded-md bg-n-hover px-2.5"
        @toggle="onSummaryToggle"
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
        <div ref="summary" class="grid gap-3 pb-2.5 pt-1 text-xs leading-4">
          <template v-for="section in summarySections" :key="section.kind">
            <div v-if="section.created.length" class="grid gap-1">
              <span class="font-medium text-n-ink">
                {{
                  t('SETTINGS_PRESETS.WILL_CREATE', {
                    type: t(`SETTINGS_PRESETS.AREAS.${section.kind}`),
                  })
                }}
              </span>
              <span
                v-for="name in section.created"
                :key="name"
                class="break-words text-n-ink-2"
              >
                {{ name }}
              </span>
            </div>
            <div v-if="section.reused.length" class="grid gap-1">
              <span class="font-medium text-n-ink">
                {{
                  t('SETTINGS_PRESETS.WILL_REUSE', {
                    type: t(`SETTINGS_PRESETS.AREAS.${section.kind}`),
                  })
                }}
              </span>
              <span
                v-for="name in section.reused"
                :key="name"
                class="break-words text-n-ink-2"
              >
                {{ name }}
              </span>
            </div>
          </template>
        </div>
      </details>
    </Dialog>
  </template>
</template>
