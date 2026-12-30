<script setup>
import { ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore } from 'dashboard/composables/store';
import LabelsAPI from 'dashboard/api/labels';
import BulkSelectBar from 'dashboard/components-next/captain/assistant/BulkSelectBar.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';

defineProps({ items: { type: Array, required: true } });
const emit = defineEmits(['deleted']);
const selection = defineModel({ type: Set, required: true });
const { t } = useI18n();
const store = useStore();
const dialog = ref(null);
const preview = ref(null);
const isLoading = ref(false);
const error = ref('');
const failures = ref([]);
const deletedCount = ref(0);

const open = async () => {
  preview.value = null;
  error.value = '';
  failures.value = [];
  deletedCount.value = 0;
  isLoading.value = true;
  dialog.value.open();
  try {
    const { data } = await LabelsAPI.getDeletionPreview([...selection.value]);
    preview.value = data;
  } catch {
    error.value = t('LABEL_MGMT.BULK.PREVIEW_ERROR');
  } finally {
    isLoading.value = false;
  }
};

const confirm = async () => {
  isLoading.value = true;
  failures.value = [];
  // One request at a time keeps large selections from flooding the server.
  // eslint-disable-next-line no-restricted-syntax
  for (const label of preview.value.labels) {
    try {
      // The same action updates the list and invalidates the API cache.
      // eslint-disable-next-line no-await-in-loop
      await store.dispatch('labels/delete', label.id);
      selection.value = new Set(
        [...selection.value].filter(id => id !== label.id)
      );
      deletedCount.value += 1;
    } catch {
      failures.value.push(label.title);
    }
  }
  preview.value = null;
  isLoading.value = false;
  emit('deleted');
};
</script>

<template>
  <BulkSelectBar
    v-if="selection.size"
    v-model="selection"
    :all-items="items"
    :select-all-label="$t('LABEL_MGMT.BULK.SELECT_ALL')"
    :selected-count-label="
      $t('LABEL_MGMT.BULK.SELECTED', { n: selection.size })
    "
    :mobile-selected-count="selection.size"
    compact-selection
    class="mb-3"
  >
    <template #actions>
      <Button
        intent="destructive"
        :label="$t('LABEL_MGMT.BULK.DELETE')"
        @click="open"
      />
      <Button
        intent="tertiary"
        :label="$t('LABEL_MGMT.BULK.CLEAR')"
        @click="selection = new Set()"
      />
    </template>
  </BulkSelectBar>
  <Dialog
    ref="dialog"
    compact
    body-scroll
    type="alert"
    :title="$t('LABEL_MGMT.BULK.TITLE')"
    :is-loading="isLoading"
    :disable-confirm-button="!preview"
    :show-confirm-button="!!preview"
    :cancel-button-label="
      !isLoading && !preview ? $t('GENERAL.CLOSE') : $t('DIALOG.BUTTONS.CANCEL')
    "
    :confirm-button-label="
      $t('LABEL_MGMT.BULK.CONFIRM', { n: preview?.labels.length })
    "
    @confirm="confirm"
  >
    <p
      v-if="isLoading && !preview"
      role="status"
      class="text-sm text-n-slate-11"
    >
      {{ $t('LABEL_MGMT.BULK.LOADING') }}
    </p>
    <p v-if="error" role="alert" class="text-sm text-n-ruby-11">{{ error }}</p>
    <div v-if="preview" class="flex flex-col gap-3 text-sm text-n-slate-12">
      <p class="m-0">
        {{
          $t('LABEL_MGMT.BULK.IMPACT', {
            n: preview.labels.length,
            contacts: preview.contacts,
            conversations: preview.conversations,
            automations: preview.automations.length,
            macros: preview.macros.length,
          })
        }}
      </p>
      <p class="m-0 break-words">
        {{ preview.labels.map(label => label.title).join(', ') }}
      </p>
      <div v-if="preview.automations.length">
        <p class="m-0 font-medium">{{ $t('LABEL_MGMT.BULK.AUTOMATIONS') }}</p>
        <ul class="m-0 ps-5">
          <li
            v-for="item in preview.automations"
            :key="item.id"
            class="break-words"
          >
            {{ item.name }}
          </li>
        </ul>
      </div>
      <div v-if="preview.macros.length">
        <p class="m-0 font-medium">{{ $t('LABEL_MGMT.BULK.MACROS') }}</p>
        <ul class="m-0 ps-5">
          <li v-for="item in preview.macros" :key="item.id" class="break-words">
            {{ item.name }}
          </li>
        </ul>
      </div>
      <p v-if="preview.automations.length || preview.macros.length" class="m-0">
        {{ $t('LABEL_MGMT.BULK.REVIEW_RULES') }}
      </p>
      <p class="m-0 font-medium">{{ $t('LABEL_MGMT.BULK.IRREVERSIBLE') }}</p>
    </div>
    <p v-if="deletedCount" role="status" class="m-0 text-sm text-n-slate-12">
      {{ $t('LABEL_MGMT.BULK.SUCCESS', { n: deletedCount }) }}
    </p>
    <div v-if="failures.length" role="alert" class="text-sm text-n-ruby-11">
      <p class="m-0">{{ $t('LABEL_MGMT.BULK.FAILED') }}</p>
      <ul class="m-0 ps-5">
        <li v-for="title in failures" :key="title" class="break-words">
          {{ title }}
        </li>
      </ul>
    </div>
  </Dialog>
</template>
