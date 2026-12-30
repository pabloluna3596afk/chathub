<script setup>
import { onBeforeUnmount, ref } from 'vue';
import { onBeforeRouteLeave, onBeforeRouteUpdate } from 'vue-router';
import { useEventListener } from '@vueuse/core';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';

const props = defineProps({
  hasUnsavedChanges: { type: Boolean, default: false },
  allowNavigation: { type: Function, default: () => false },
});
const emit = defineEmits(['discard']);
const leaveDialog = ref(null);
let resolveLeave = null;

const requestLeave = () => {
  if (!props.hasUnsavedChanges) return true;
  if (resolveLeave) return false;
  leaveDialog.value.open();
  return new Promise(resolve => {
    resolveLeave = resolve;
  });
};
const finishLeave = leave => {
  const resolve = resolveLeave;
  resolveLeave = null;
  leaveDialog.value.close();
  if (leave) emit('discard');
  resolve?.(leave);
};
const guardNavigation = to => props.allowNavigation(to) || requestLeave();
onBeforeRouteLeave(guardNavigation);
onBeforeRouteUpdate(guardNavigation);
useEventListener(window, 'beforeunload', event => {
  if (!props.hasUnsavedChanges) return;
  event.preventDefault();
  event.returnValue = '';
});
onBeforeUnmount(() => finishLeave(false));
defineExpose({ requestLeave });
</script>

<template>
  <Dialog
    ref="leaveDialog"
    type="alert"
    :title="$t('MACROS.EDITOR.LEAVE_TITLE')"
    :description="$t('MACROS.EDITOR.LEAVE_DESCRIPTION')"
    :confirm-button-label="$t('MACROS.EDITOR.LEAVE_CONFIRM')"
    :cancel-button-label="$t('MACROS.EDITOR.KEEP_EDITING')"
    @confirm="finishLeave(true)"
    @close="finishLeave(false)"
  />
</template>
