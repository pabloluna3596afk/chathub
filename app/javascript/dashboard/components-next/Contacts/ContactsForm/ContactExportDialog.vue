<script setup>
import {
  useContactOwner,
  hasContactOwnerFilter,
} from 'dashboard/composables/useContactOwner';
import { ref, computed } from 'vue';
import { useMapGetter } from 'dashboard/composables/store';
import { useUISettings } from 'dashboard/composables/useUISettings';
import { useRoute } from 'vue-router';
import { useI18n } from 'vue-i18n';
import filterQueryGenerator from 'dashboard/helper/filterQueryGenerator';
import {
  buildCustomColumns,
  resolveVisibleColumns,
  tableColumnsToExportKeys,
} from 'dashboard/helper/contactTableColumns';

import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import Button from 'dashboard/components-next/button/Button.vue';

const props = defineProps({ isExporting: { type: Boolean, default: false } });
const emit = defineEmits(['export']);
const { contactColumns, contactOwnerEnabled } = useContactOwner();

const { t } = useI18n();
const route = useRoute();
const { uiSettings } = useUISettings();

const dialogRef = ref(null);
const selectedFormat = ref('xlsx');
const selectedExportKeys = ref([]);

const segments = useMapGetter('customViews/getContactCustomViews');
const appliedFilters = useMapGetter('contacts/getAppliedContactFilters');
const uiFlags = useMapGetter('contacts/getUIFlags');
const getAttributesByModel = useMapGetter('attributes/getAttributesByModel');
const isExportingContact = computed(
  () => props.isExporting || uiFlags.value.isExporting
);

const contactAttributeDefs = computed(
  () => getAttributesByModel.value('contact_attribute') || []
);

const customColumns = computed(() =>
  buildCustomColumns(contactAttributeDefs.value)
);

const exportableOptions = computed(() => {
  const standard = contactColumns.value
    .filter(col => col.exportKey)
    .map(col => ({
      key: col.exportKey,
      label: t(`CONTACTS_LAYOUT.TABLE.COLUMNS.${col.labelKey}`),
    }));
  const customs = customColumns.value.map(col => ({
    key: col.exportKey,
    label: col.label,
  }));
  return [
    { key: 'id', label: t('CONTACTS_LAYOUT.TABLE.COLUMNS.ID') },
    ...standard,
    ...customs,
  ];
});

const syncSelectionFromTable = () => {
  const availableTableKeys = [
    ...contactColumns.value.map(c => c.key),
    ...customColumns.value.map(c => c.key),
  ];
  const visible = resolveVisibleColumns(
    uiSettings.value?.contacts_table_columns,
    availableTableKeys,
    customColumns.value
  );
  selectedExportKeys.value = tableColumnsToExportKeys(visible, {
    includeId: true,
  });
};

const activeSegmentId = computed(() => route.params.segmentId);
const activeSegment = computed(() =>
  activeSegmentId.value
    ? segments.value.find(view => view.id === Number(activeSegmentId.value))
    : undefined
);

const formatOptions = computed(() => [
  {
    value: 'xlsx',
    label: t('CONTACTS_LAYOUT.HEADER.ACTIONS.EXPORT_CONTACT.FORMAT_XLSX'),
  },
  {
    value: 'csv',
    label: t('CONTACTS_LAYOUT.HEADER.ACTIONS.EXPORT_CONTACT.FORMAT_CSV'),
  },
]);

const unavailableOwnerFilter = computed(
  () =>
    !contactOwnerEnabled.value &&
    hasContactOwnerFilter(activeSegment.value?.query || appliedFilters.value)
);

const selectedSet = computed(() => new Set(selectedExportKeys.value));

const toggleExportKey = (key, checked) => {
  const next = new Set(selectedExportKeys.value);
  if (checked) next.add(key);
  else next.delete(key);
  selectedExportKeys.value = exportableOptions.value
    .map(opt => opt.key)
    .filter(k => next.has(k));
};

const selectAllExportKeys = () => {
  selectedExportKeys.value = exportableOptions.value.map(opt => opt.key);
};

const exportContacts = async () => {
  if (unavailableOwnerFilter.value) return;
  let query = { payload: [] };

  if (activeSegmentId.value && activeSegment.value) {
    query = activeSegment.value.query;
  } else if (Object.keys(appliedFilters.value).length > 0) {
    query = filterQueryGenerator(appliedFilters.value);
  }

  const columnNames =
    selectedExportKeys.value.length > 0
      ? selectedExportKeys.value.filter(key =>
          exportableOptions.value.some(option => option.key === key)
        )
      : tableColumnsToExportKeys(
          resolveVisibleColumns(
            null,
            contactColumns.value.map(c => c.key),
            customColumns.value
          ),
          { includeId: true }
        );

  emit('export', {
    ...query,
    label: route.params.label || '',
    export_format: selectedFormat.value,
    column_names: columnNames,
  });
};

const onDialogOpen = () => {
  syncSelectionFromTable();
};

defineExpose({ dialogRef, onDialogOpen });
</script>

<template>
  <Dialog
    ref="dialogRef"
    :title="t('CONTACTS_LAYOUT.HEADER.ACTIONS.EXPORT_CONTACT.TITLE')"
    :description="
      t('CONTACTS_LAYOUT.HEADER.ACTIONS.EXPORT_CONTACT.DESCRIPTION')
    "
    :confirm-button-label="
      t('CONTACTS_LAYOUT.HEADER.ACTIONS.EXPORT_CONTACT.CONFIRM')
    "
    :is-loading="isExportingContact"
    :disable-confirm-button="
      isExportingContact ||
      unavailableOwnerFilter ||
      selectedExportKeys.length === 0
    "
    @confirm="exportContacts"
  >
    <div class="flex flex-col gap-5">
      <RouterLink
        :to="{
          name: 'settings_data_exports',
          params: { accountId: route.params.accountId },
        }"
        class="text-sm text-n-brand underline underline-offset-2"
      >
        {{ t('DATA_EXPORTS.VIEW_HISTORY') }}
      </RouterLink>
      <p
        v-if="unavailableOwnerFilter"
        role="alert"
        class="text-sm text-n-ruby-11"
      >
        {{ t('CONTACT_OWNER.FILTER_DISABLED') }}
      </p>
      <fieldset class="flex flex-col gap-2">
        <legend class="text-sm font-medium text-n-slate-12">
          {{ t('CONTACTS_LAYOUT.HEADER.ACTIONS.EXPORT_CONTACT.FORMAT_LABEL') }}
        </legend>
        <label
          v-for="option in formatOptions"
          :key="option.value"
          class="flex items-center gap-2 text-sm text-n-slate-11 cursor-pointer"
        >
          <input
            v-model="selectedFormat"
            type="radio"
            name="contact-export-format"
            :value="option.value"
            class="accent-n-brand"
          />
          {{ option.label }}
        </label>
      </fieldset>

      <fieldset class="flex flex-col gap-2">
        <div class="flex items-center justify-between gap-2">
          <legend class="text-sm font-medium text-n-slate-12">
            {{
              t('CONTACTS_LAYOUT.HEADER.ACTIONS.EXPORT_CONTACT.COLUMNS_LABEL')
            }}
          </legend>
          <div class="flex items-center gap-1">
            <Button
              type="button"
              size="xs"
              variant="ghost"
              color="slate"
              :label="
                t(
                  'CONTACTS_LAYOUT.HEADER.ACTIONS.EXPORT_CONTACT.USE_TABLE_COLUMNS'
                )
              "
              @click="syncSelectionFromTable"
            />
            <Button
              type="button"
              size="xs"
              variant="ghost"
              color="slate"
              :label="t('CONTACTS_LAYOUT.HEADER.ACTIONS.COLUMNS.ALL')"
              @click="selectAllExportKeys"
            />
          </div>
        </div>
        <p class="text-xs text-n-slate-11">
          {{ t('CONTACTS_LAYOUT.HEADER.ACTIONS.EXPORT_CONTACT.COLUMNS_HINT') }}
        </p>
        <div
          class="flex flex-col gap-2 max-h-48 overflow-y-auto rounded-lg border border-n-weak p-3"
        >
          <label
            v-for="option in exportableOptions"
            :key="option.key"
            class="flex items-center gap-2 text-sm text-n-slate-12 cursor-pointer"
          >
            <Checkbox
              :model-value="selectedSet.has(option.key)"
              @change="
                event => toggleExportKey(option.key, event.target.checked)
              "
            />
            <span class="truncate">{{ option.label }}</span>
          </label>
        </div>
      </fieldset>
    </div>
  </Dialog>
</template>
