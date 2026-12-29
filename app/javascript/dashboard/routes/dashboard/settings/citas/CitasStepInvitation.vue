<script setup>
import { nextTick, onMounted, ref, watch } from 'vue';
import Button from 'dashboard/components-next/button/Button.vue';
import SidePanel from 'dashboard/components-next/side-panel/SidePanel.vue';
import UnsavedChangesGuard from 'dashboard/components-next/UnsavedChangesGuard.vue';
import CalendarInvitationSettings from './CalendarInvitationSettings.vue';

const props = defineProps({ expanded: Boolean, disabled: Boolean });
const panel = ref(null);
const settings = ref(null);
const guard = ref(null);
const dirty = ref(false);
const saving = ref(false);
const trigger = ref(null);
const open = async () => {
  await panel.value.open();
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
    if (success) panel.value.close();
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
  <Button
    ref="trigger"
    type="button"
    intent="link"
    class="self-start"
    :label="$t('CITAS_SCREEN.STEP_INVITATION')"
    :disabled="disabled"
    data-testid="citas-invitation-step"
    @click="open"
  />
  <SidePanel
    ref="panel"
    width="lg"
    full-screen-on-mobile
    :title="$t('CITAS_SCREEN.STEP_INVITATION')"
    :before-close="beforeClose"
    @close="trigger?.$el?.focus()"
  >
    <CalendarInvitationSettings
      ref="settings"
      external-save
      @dirty="dirty = $event"
    />
    <template #footer>
      <div class="flex justify-end gap-2">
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
    </template>
    <UnsavedChangesGuard ref="guard" :has-unsaved-changes="dirty" />
  </SidePanel>
</template>
