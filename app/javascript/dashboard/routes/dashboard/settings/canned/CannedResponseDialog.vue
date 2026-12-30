<script setup>
import { computed, onMounted, provide, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useVuelidate } from '@vuelidate/core';
import { minLength, required } from '@vuelidate/validators';
import { useAlert } from 'dashboard/composables';
import { useAdmin } from 'dashboard/composables/useAdmin';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import Button from 'dashboard/components-next/button/Button.vue';
import Modal from 'dashboard/components/Modal.vue';
import UnsavedChangesGuard from 'dashboard/components-next/UnsavedChangesGuard.vue';
import WootMessageEditor from 'dashboard/components/widgets/WootWriter/Editor.vue';
import ToolCategoryPicker from 'dashboard/components-next/ToolList/ToolCategoryPicker.vue';
import InsertVariableButton from 'dashboard/components-next/variable/InsertVariableButton.vue';
import CannedResponseFiles from './CannedResponseFiles.vue';
import CannedResponsePreview from './CannedResponsePreview.vue';

const props = defineProps({
  cannedResponse: { type: Object, default: () => ({}) },
  categories: { type: Array, default: () => [] },
});
const emit = defineEmits(['close']);
const { t } = useI18n();
const { isAdmin } = useAdmin();
const store = useStore();
const inboxes = useMapGetter('inboxes/getInboxes');
const boundary = ref(null);
const editor = ref(null);
provide('comboboxBoundary', boundary);
provide('compactActionMenu', true);
const shortCode = ref(props.cannedResponse.short_code ?? '');
const category = ref(props.cannedResponse.category ?? '');
const content = ref(props.cannedResponse.content ?? '');
const files = ref([...(props.cannedResponse.files ?? [])]);
const inlineImages = ref([...(props.cannedResponse.inline_images ?? [])]);
const visibility = ref(
  props.cannedResponse.visibility ?? (isAdmin.value ? 'global' : 'personal')
);
const leaveGuard = ref(null);
const snapshot = computed(() =>
  JSON.stringify({
    shortCode: shortCode.value,
    category: category.value,
    content: content.value,
    visibility: visibility.value,
    files: files.value.map(file => file.signed_id || file),
  })
);
const savedSnapshot = ref(snapshot.value);
const requestLeave = () => leaveGuard.value.requestLeave();
const requestClose = async () => {
  if (await requestLeave()) emit('close');
};
const isSaving = ref(false);
const pendingImageUploads = ref(0);
const isEditing = computed(() => Boolean(props.cannedResponse.id));
const v$ = useVuelidate(
  { shortCode: { required, minLength: minLength(2) }, content: { required } },
  { shortCode, content }
);
const canSave = computed(
  () =>
    !v$.value.$invalid &&
    !isSaving.value &&
    !pendingImageUploads.value &&
    files.value.every(file => file.signed_id)
);
const title = computed(() =>
  isEditing.value
    ? `${t('CANNED_MGMT.EDIT.TITLE')} - ${props.cannedResponse.short_code}`
    : t('CANNED_MGMT.ADD.TITLE')
);
const visibilityOptions = computed(() => [
  {
    value: 'global',
    label: t('CANNED_MGMT.ADD.FORM.VISIBILITY.GLOBAL.LABEL'),
    description: t('CANNED_MGMT.ADD.FORM.VISIBILITY.GLOBAL.DESCRIPTION'),
  },
  {
    value: 'personal',
    label: t('CANNED_MGMT.ADD.FORM.VISIBILITY.PERSONAL.LABEL'),
    description: t('CANNED_MGMT.ADD.FORM.VISIBILITY.PERSONAL.DESCRIPTION'),
  },
]);
const submitLabel = computed(() =>
  isEditing.value
    ? t('CANNED_MGMT.EDIT.FORM.SUBMIT')
    : t('CANNED_MGMT.ADD.FORM.SUBMIT')
);
const onImageUpload = uploading => {
  pendingImageUploads.value += uploading ? 1 : -1;
};
const save = async () => {
  v$.value.$touch();
  if (!canSave.value) return;
  isSaving.value = true;
  const submittedSnapshot = snapshot.value;
  try {
    const payload = {
      short_code: shortCode.value,
      category: category.value || null,
      content: content.value,
      visibility: visibility.value,
      files: files.value.map(file => file.signed_id),
    };
    if (isEditing.value) {
      await store.dispatch('updateCannedResponse', {
        id: props.cannedResponse.id,
        ...payload,
      });
      useAlert(t('CANNED_MGMT.EDIT.API.SUCCESS_MESSAGE'));
    } else {
      await store.dispatch('createCannedResponse', payload);
      useAlert(
        isAdmin.value
          ? t('CANNED_MGMT.ADD.API.SUCCESS_MESSAGE')
          : t('CANNED_MGMT.ADD.API.SUCCESS_MESSAGE_PENDING')
      );
    }
    savedSnapshot.value = submittedSnapshot;
    emit('close');
  } catch (error) {
    useAlert(error?.message || t('CANNED_MGMT.ADD.API.ERROR_MESSAGE'));
  } finally {
    isSaving.value = false;
  }
};
onMounted(() => store.dispatch('inboxes/get'));
</script>

<template>
  <Modal
    show
    size="medium"
    :before-close="requestLeave"
    class="[&_.modal-container]:!w-[calc(100%-2rem)] [&_.modal-container]:!max-w-5xl [&_.modal-container]:!max-h-[calc(100dvh-2rem)] [&_.modal-container]:!overflow-hidden"
    @close="emit('close')"
  >
    <form
      ref="boundary"
      class="flex max-h-[calc(100dvh-2rem)] flex-col !p-0"
      @submit.prevent="save"
    >
      <h3
        class="m-0 shrink-0 border-b border-n-weak px-3.5 py-3.5 pe-14 text-heading-2 text-n-slate-12"
      >
        {{ title }}
      </h3>
      <div
        v-overlay-scrollbar
        class="flex min-h-0 flex-col gap-3.5 overflow-y-auto p-3.5 lg:flex-row"
      >
        <div class="flex min-w-0 flex-1 flex-col gap-3">
          <div class="grid gap-3 sm:grid-cols-2">
            <label
              class="!m-0 min-w-0 !text-sm"
              :class="{ error: v$.shortCode.$error }"
            >
              <span class="block">{{
                t('CANNED_MGMT.ADD.FORM.SHORT_CODE.LABEL')
              }}</span>
              <input
                v-model="shortCode"
                type="text"
                class="!mb-0 !mt-1.5 !h-8"
                :aria-invalid="v$.shortCode.$dirty && v$.shortCode.$invalid"
                aria-describedby="canned-short-code-help"
                @blur="v$.shortCode.$touch"
              />
              <span
                id="canned-short-code-help"
                class="mt-1 block text-xs font-normal text-n-slate-11"
              >
                {{ t('CANNED_MGMT.ADD.FORM.SHORT_CODE.MIN_LENGTH') }}
              </span>
            </label>
            <ToolCategoryPicker
              v-model="category"
              :categories="categories"
              :label="t('CANNED_MGMT.ADD.FORM.CATEGORY.LABEL')"
              :placeholder="t('CANNED_MGMT.ADD.FORM.CATEGORY.PLACEHOLDER')"
              :create-label="t('CANNED_MGMT.CATEGORY.CREATE')"
              :clear-label="t('CANNED_MGMT.CATEGORY.CLEAR')"
              inline-clear
            />
          </div>
          <div>
            <span class="mb-1 block text-sm text-n-slate-12">
              {{ t('CANNED_MGMT.ADD.FORM.CONTENT.LABEL') }}
            </span>
            <WootMessageEditor
              ref="editor"
              v-model="v$.content.$model"
              class="rounded-lg border border-n-weak bg-n-alpha-2 [&_.ProseMirror-menubar]:!flex [&_.ProseMirror-menubar]:!h-auto [&_.ProseMirror-menubar]:!min-h-[2.75rem] [&_.ProseMirror-menubar]:!items-center [&_.ProseMirror-menubar]:!gap-1 [&_.ProseMirror-menubar]:!overflow-y-hidden [&_.ProseMirror-menubar]:!max-w-full [&_.ProseMirror-menubar]:!flex-nowrap [&_.ProseMirror-menubar]:!overflow-x-auto [&_.ProseMirror-menubar]:!whitespace-nowrap [&_.ProseMirror-menubar]:!p-2 [&_.ProseMirror-menuitem]:!m-0 [&_.ProseMirror-menuitem]:!size-7 [&_.ProseMirror-menuitem]:!shrink-0 [&_.ProseMirror-icon]:!box-border [&_.ProseMirror-icon]:!size-7 [&_.ProseMirror-icon]:!p-1.5 [&_.ProseMirror-woot-style]:!min-h-[10rem] [&_.ProseMirror-woot-style]:!max-h-[14rem] [&_.ProseMirror-woot-style]:!px-3 [&_.ProseMirror-woot-style]:!py-2.5 [&_.ProseMirror-woot-style]:!text-sm [&_.ProseMirror-woot-style]:!leading-6 [&_.ProseMirror-woot-style>:first-child]:!mt-0 [&_.ProseMirror-woot-style>:last-child]:!mb-0 [&_.ProseMirror-woot-style_ul]:!ps-5 [&_.ProseMirror-woot-style_ol]:!ps-5"
              channel-type="Context::CannedResponse"
              enable-variables
              :enable-canned-responses="false"
              :placeholder="t('CANNED_MGMT.ADD.FORM.CONTENT.PLACEHOLDER')"
              @toggle-image-upload="onImageUpload"
              @inline-image-uploaded="inlineImages.push($event)"
            />
            <InsertVariableButton
              class="mt-2"
              @insert="editor.insertVariable($event)"
              @close="editor.focusEditorInputField(null)"
            />
            <p
              data-visual-code-example
              class="mb-0 mt-1 text-xs text-n-slate-11"
            >
              {{ t('CANNED_MGMT.ADD.FORM.CONTENT.VARIABLES_HELP') }}
            </p>
          </div>
          <CannedResponseFiles v-model="files" />
          <p class="m-0 text-xs text-n-slate-11">
            {{ t('CANNED_MGMT.FILES.NOTE') }}
          </p>
          <fieldset v-if="isAdmin" class="m-0 min-w-0 border-0 p-0">
            <legend class="mb-2 text-sm text-n-slate-12">
              {{ t('CANNED_MGMT.ADD.FORM.VISIBILITY.LABEL') }}
            </legend>
            <div class="grid grid-cols-1 gap-2 sm:grid-cols-2">
              <label
                v-for="option in visibilityOptions"
                :key="option.value"
                class="m-0 flex cursor-pointer items-start gap-2 rounded-lg border border-n-weak p-2 text-sm"
                :class="{ 'bg-n-blue-2': visibility === option.value }"
              >
                <input
                  v-model="visibility"
                  type="radio"
                  :value="option.value"
                />
                <span>
                  {{ option.label }}
                  <span class="mt-1 block text-xs font-normal text-n-slate-11">
                    {{ option.description }}
                  </span>
                </span>
              </label>
            </div>
          </fieldset>
          <p v-else class="m-0 text-xs text-n-slate-11">
            {{ t('CANNED_MGMT.ADD.AGENT_PENDING_HINT') }}
          </p>
        </div>
        <CannedResponsePreview
          v-if="inboxes?.length"
          :inboxes="inboxes"
          :content="content"
          :files="files"
          :inline-images="inlineImages"
        />
      </div>
      <div
        class="flex shrink-0 justify-end gap-2 border-t border-n-weak px-3.5 py-3.5"
      >
        <Button
          type="button"
          intent="secondary"
          :label="t('CANNED_MGMT.ADD.CANCEL_BUTTON_TEXT')"
          @click="requestClose"
        />
        <Button
          type="submit"
          intent="primary"
          :disabled="!canSave"
          :is-loading="isSaving"
          :label="submitLabel"
        />
      </div>
    </form>
  </Modal>
  <UnsavedChangesGuard
    ref="leaveGuard"
    :has-unsaved-changes="snapshot !== savedSnapshot || pendingImageUploads > 0"
  />
</template>
