<script setup>
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import UnsavedChangesGuard from 'dashboard/components-next/UnsavedChangesGuard.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Input from 'dashboard/components-next/input/Input.vue';

const props = defineProps({
  reason: { type: Object, default: null },
  isLoading: { type: Boolean, default: false },
  error: { type: String, default: '' },
});
const emit = defineEmits(['save']);
const { t } = useI18n();
const dialog = ref(null);
const leaveGuard = ref(null);
const isOpen = ref(false);
const name = ref('');
const valid = computed(
  () => name.value.trim().length > 0 && name.value.trim().length <= 60
);
watch(
  () => props.reason,
  reason => {
    name.value = reason?.name || '';
  },
  { immediate: true }
);
const open = reason => {
  name.value = reason?.name || '';
  isOpen.value = true;
  dialog.value?.open();
};
const save = () => {
  if (valid.value) emit('save', name.value.trim());
};
defineExpose({
  open,
  close: () => {
    isOpen.value = false;
    dialog.value?.close();
  },
});
</script>

<template>
  <Dialog
    ref="dialog"
    :before-close="() => leaveGuard.requestLeave()"
    compact
    type="edit"
    :title="
      reason
        ? t('SALES_PIPELINE.SETTINGS.REASONS.EDIT_TITLE')
        : t('SALES_PIPELINE.SETTINGS.REASONS.ADD_TITLE')
    "
    :confirm-button-label="t('SALES_PIPELINE.SETTINGS.SAVE')"
    :disable-confirm-button="!valid"
    :is-loading="isLoading"
    @close="isOpen = false"
    @confirm="save"
  >
    <div class="flex flex-col gap-2">
      <Input
        v-model="name"
        :label="t('SALES_PIPELINE.SETTINGS.REASONS.NAME')"
        :message="
          name.length > 60
            ? t('SALES_PIPELINE.SETTINGS.REASONS.NAME_LIMIT')
            : ''
        "
        :message-type="name.length > 60 ? 'error' : 'info'"
      />
      <p v-if="error" role="alert" class="text-sm text-n-ruby-11">
        {{ error }}
      </p>
    </div>
  </Dialog>
  <UnsavedChangesGuard
    ref="leaveGuard"
    :has-unsaved-changes="isOpen && name !== (props.reason?.name || '')"
  />
</template>
