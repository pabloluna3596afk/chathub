<script setup>
import { nextTick, onMounted, ref, watch } from 'vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Modal from 'dashboard/components/Modal.vue';
import UnsavedChangesGuard from 'dashboard/components-next/UnsavedChangesGuard.vue';
import CalendarInvitationSettings from './CalendarInvitationSettings.vue';

const props = defineProps({ expanded: Boolean, disabled: Boolean });
const shown = ref(false);
const settings = ref(null);
const guard = ref(null);
const dirty = ref(false);
const saving = ref(false);
const trigger = ref(null);
const open = async () => {
  dirty.value = false;
  shown.value = true;
  await nextTick();
};
const beforeClose = async () => {
  if (!(await guard.value.requestLeave())) return false;
  settings.value?.discard();
  return true;
};
const save = async () => {
  saving.value = true;
  try {
    const success = await settings.value.save();
    if (success) shown.value = false;
  } finally {
    saving.value = false;
  }
};
watch(
  () => props.expanded,
  value => {
    if (value) open();
  }
);
onMounted(() => {
  if (props.expanded) open();
});
defineExpose({ open });
</script>

<template>
  <button
    ref="trigger"
    type="button"
    class="flex w-full items-center justify-between gap-3 rounded-md px-2.5 py-2 text-start text-body-main text-n-slate-12 hover:bg-n-alpha-2 focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand disabled:opacity-60"
    :disabled="disabled"
    data-testid="citas-invitation-step"
    @click="open"
  >
    <span>{{ $t('CITAS_SCREEN.STEP_INVITATION') }}</span>
    <span
      class="i-lucide-chevron-right size-3.5 shrink-0 text-n-slate-11"
      aria-hidden="true"
    />
  </button>
  <Modal
    v-if="shown"
    show
    size="medium"
    class="[&_.modal-container]:!w-[calc(100%-2rem)] [&_.modal-container]:!max-w-5xl [&_.modal-container]:!max-h-[calc(100dvh-2rem)] [&_.modal-container]:!overflow-hidden"
    :before-close="beforeClose"
    @close="
      shown = false;
      trigger?.focus();
    "
  >
    <div class="flex max-h-[calc(100dvh-2rem)] flex-col">
      <h3
        class="m-0 shrink-0 border-b border-n-weak px-3.5 py-3.5 pe-14 text-heading-2 text-n-slate-12"
      >
        {{ $t('CITAS_SCREEN.STEP_INVITATION') }}
      </h3>
      <div v-overlay-scrollbar class="min-h-0 overflow-y-auto p-3.5">
        <CalendarInvitationSettings
          ref="settings"
          external-save
          @dirty="dirty = $event"
        />
      </div>
      <div class="flex shrink-0 justify-end gap-2 border-t border-n-weak p-3.5">
        <Button
          intent="secondary"
          :label="$t('APPOINTMENTS_SETUP.DISCARD')"
          :disabled="saving || !dirty"
          @click="settings.discard()"
        />
        <Button
          intent="primary"
          :label="$t('APPOINTMENTS_SETUP.SAVE')"
          :disabled="!settings?.canSave"
          :is-loading="saving"
          @click="save"
        />
      </div>
    </div>
    <UnsavedChangesGuard ref="guard" :has-unsaved-changes="dirty" />
  </Modal>
</template>
