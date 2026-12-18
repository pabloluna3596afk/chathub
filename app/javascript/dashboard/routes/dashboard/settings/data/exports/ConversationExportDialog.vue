<script setup>
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute, useRouter } from 'vue-router';
import { useAlert } from 'dashboard/composables';
import { useMapGetter } from 'dashboard/composables/store';
import { useAbortableRequest } from 'dashboard/composables/useAbortableRequest';
import DataExportsAPI from 'dashboard/api/dataExports';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import { conversationExportOptions } from './conversationOptions';

const props = defineProps({
  appliedFilters: { type: Array, default: () => [] },
  activeFolder: { type: Object, default: null },
  listFilters: { type: Object, default: () => ({}) },
});
const { t, te } = useI18n();
const router = useRouter();
const route = useRoute();
const attributes = useMapGetter('attributes/getAttributesByModel');
const dialogRef = ref(null);
const format = ref('xlsx');
const history = ref(false);
const columns = ref([]);
const available = ref([]);
const sample = ref(null);
const error = ref('');
const creating = ref(false);
const schemaRequest = useAbortableRequest();
const previewRequest = useAbortableRequest();
const historyRoute = computed(() => ({
  name: 'settings_data_exports',
  params: { accountId: route.params.accountId },
}));
const options = computed(() =>
  conversationExportOptions({
    appliedFilters: props.appliedFilters,
    activeFolder: props.activeFolder,
    listFilters: props.listFilters,
    columns: columns.value,
    format: format.value,
    history: history.value,
  })
);
const customLabels = computed(() => {
  const conversation = attributes.value('conversation_attribute');
  const contacts = attributes.value('contact_attribute');
  const labels = Object.fromEntries(
    conversation.map(item => [item.attribute_key, item.attribute_display_name])
  );
  contacts.forEach(item => {
    const key =
      item.attribute_key in labels
        ? `contact_${item.attribute_key}`
        : item.attribute_key;
    labels[key] = item.attribute_display_name;
  });
  return labels;
});
const labelFor = column => {
  const key = `DATA_EXPORTS.FIELDS.${column.replace('metrics:', '')}`;
  return te(key) ? t(key) : customLabels.value[column] || column;
};
const open = async () => {
  error.value = '';
  sample.value = null;
  available.value = [];
  columns.value = [];
  dialogRef.value.open();
  try {
    const response = await schemaRequest.run(signal =>
      DataExportsAPI.schema({ signal })
    );
    if (!response) return;
    available.value = response.data.columns;
    columns.value = response.data.default_columns;
  } catch {
    error.value = t('DATA_EXPORTS.LOAD_ERROR');
  }
};
const preview = async () => {
  error.value = '';
  try {
    const response = await previewRequest.run(signal =>
      DataExportsAPI.preview(options.value, { signal })
    );
    if (response) sample.value = response.data.rows;
  } catch {
    error.value = t('DATA_EXPORTS.PREVIEW_ERROR');
  }
};
const create = async () => {
  if (creating.value) return;
  creating.value = true;
  const accountId = route.params.accountId;
  try {
    const response = await DataExportsAPI.create(options.value);
    if (route.params.accountId !== accountId) return;
    dialogRef.value.close();
    useAlert(t('DATA_EXPORTS.STARTED'));
    await router.push({
      name: 'settings_data_export_show',
      params: { accountId, dataExportId: response.data.id },
    });
  } catch (failure) {
    error.value =
      failure.response?.status === 409
        ? t('DATA_EXPORTS.CAPACITY_FULL')
        : failure.response?.data?.message || t('DATA_EXPORTS.ACTION_ERROR');
  } finally {
    creating.value = false;
  }
};
const close = () => {
  schemaRequest.abort();
  previewRequest.abort();
};
watch(
  options,
  () => {
    previewRequest.abort();
    sample.value = null;
  },
  { deep: true }
);
defineExpose({ open });
</script>

<template>
  <Dialog
    ref="dialogRef"
    width="2xl"
    body-scroll
    :title="t('CHAT_LIST.EXPORT_CONVERSATION.TITLE')"
    :description="t('DATA_EXPORTS.DESCRIPTION')"
    :confirm-button-label="t('CHAT_LIST.EXPORT_CONVERSATION.CONFIRM')"
    :disable-confirm-button="
      creating || !columns.length || schemaRequest.isPending.value
    "
    :is-loading="creating"
    @confirm="create"
    @close="close"
  >
    <div class="flex flex-col gap-5">
      <p v-if="error" role="alert" class="text-body-main text-n-ruby-11">
        {{ error }}
      </p>
      <Button
        intent="link"
        :label="t('DATA_EXPORTS.VIEW_HISTORY')"
        @click="router.push(historyRoute)"
      />
      <fieldset class="flex flex-wrap gap-4">
        <legend class="mb-2 text-body-main font-medium text-n-slate-12">
          {{ t('CHAT_LIST.EXPORT_CONVERSATION.FORMAT_LABEL') }}
        </legend>
        <label
          v-for="value in ['xlsx', 'csv']"
          :key="value"
          class="inline-flex min-h-11 cursor-pointer items-center gap-2 text-body-main text-n-slate-12"
        >
          <input
            v-model="format"
            type="radio"
            name="data-export-format"
            :value="value"
            class="accent-n-brand"
          />
          {{ t(`CHAT_LIST.EXPORT_CONVERSATION.FORMAT_${value.toUpperCase()}`) }}
        </label>
      </fieldset>
      <div>
        <label
          class="flex min-h-11 cursor-pointer items-center gap-3 text-body-main text-n-slate-12"
        >
          <Checkbox v-model="history" />
          {{ t('DATA_EXPORTS.INCLUDE_HISTORY') }}
        </label>
        <p class="text-body-main text-n-slate-11">
          {{ t('DATA_EXPORTS.HISTORY_HINT') }}
        </p>
      </div>
      <fieldset>
        <legend class="mb-2 text-body-main font-medium text-n-slate-12">
          {{ t('DATA_EXPORTS.SELECT_COLUMNS') }}
        </legend>
        <Button
          v-if="available.length"
          intent="tertiary"
          :label="t('DATA_EXPORTS.ALL_COLUMNS')"
          @click="columns = [...available]"
        />
        <div class="grid grid-cols-1 gap-x-4 sm:grid-cols-2">
          <label
            v-for="column in available"
            :key="column"
            class="flex min-h-11 cursor-pointer items-center gap-3 break-words text-body-main text-n-slate-12"
          >
            <input
              v-model="columns"
              type="checkbox"
              :value="column"
              :disabled="column === 'display_id'"
              class="size-4 shrink-0 accent-n-brand"
            />
            {{ labelFor(column) }}
          </label>
        </div>
      </fieldset>
      <Button
        intent="secondary"
        :label="t('DATA_EXPORTS.PREVIEW')"
        :disabled="!columns.length"
        :is-loading="previewRequest.isPending.value"
        @click="preview"
      />
      <p
        v-if="sample && !sample.length"
        role="status"
        class="text-body-main text-n-slate-11"
      >
        {{ t('DATA_EXPORTS.PREVIEW_EMPTY') }}
      </p>
      <div
        v-else-if="sample"
        role="region"
        :aria-label="t('DATA_EXPORTS.PREVIEW')"
        tabindex="0"
        class="max-h-64 overflow-auto rounded-lg border border-n-weak"
      >
        <table class="w-full text-start text-body-small text-n-slate-12">
          <thead>
            <tr>
              <th
                v-for="column in columns"
                :key="column"
                scope="col"
                class="whitespace-nowrap p-3 text-start"
              >
                {{ labelFor(column) }}
              </th>
            </tr>
          </thead>
          <tbody>
            <tr
              v-for="(row, index) in sample"
              :key="index"
              class="border-t border-n-weak"
            >
              <td
                v-for="(value, cell) in row"
                :key="cell"
                class="min-w-32 max-w-64 break-words p-3"
              >
                {{ value }}
              </td>
            </tr>
          </tbody>
        </table>
      </div>
    </div>
  </Dialog>
</template>
