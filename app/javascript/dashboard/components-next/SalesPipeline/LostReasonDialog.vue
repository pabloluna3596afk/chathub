<script setup>
import { onMounted, ref } from 'vue';
import UnsavedChangesGuard from 'dashboard/components-next/UnsavedChangesGuard.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
defineProps({
  reasons: { type: Array, required: true },
  busy: { type: Boolean, default: false },
  error: { type: String, default: '' },
});
const emit = defineEmits(['confirm', 'close']);
const dialog = ref(null);
const leaveGuard = ref(null);
const isOpen = ref(false);
const reasonId = ref('');
const note = ref('');
onMounted(() => {
  isOpen.value = true;
  dialog.value.open();
});
</script>

<template>
  <Dialog
    ref="dialog"
    :before-close="() => leaveGuard.requestLeave()"
    compact
    :title="$t('SALES_PIPELINE.CONFIRM.lose')"
    :confirm-button-label="$t('SALES_PIPELINE.CONFIRM_ACTION')"
    :disable-confirm-button="busy || !reasonId"
    :is-loading="busy"
    @close="
      isOpen = false;
      emit('close');
    "
    @confirm="
      reasonId &&
        emit('confirm', { lost_reason_id: reasonId, lost_note: note || null })
    "
  >
    <fieldset class="flex flex-col gap-2 mb-3">
      <legend class="mb-2 text-sm font-medium">
        {{ $t('SALES_PIPELINE.REASON_REQUIRED') }}
      </legend>
      <div class="flex flex-wrap gap-2">
        <Button
          v-for="reason in reasons"
          :key="reason.value"
          type="button"
          :label="reason.label"
          :intent="reasonId === reason.value ? 'primary' : 'secondary'"
          :aria-pressed="reasonId === reason.value"
          :disabled="busy"
          @click="reasonId = reason.value"
        />
      </div>
    </fieldset>
    <Input
      v-model="note"
      :maxlength="280"
      :disabled="busy"
      :label="$t('SALES_PIPELINE.LOST_NOTE')"
    />
    <p v-if="error" role="alert" class="text-n-ruby-11">{{ error }}</p>
  </Dialog>
  <UnsavedChangesGuard
    ref="leaveGuard"
    :has-unsaved-changes="isOpen && Boolean(reasonId || note)"
  />
</template>
