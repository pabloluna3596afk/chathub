<script setup>
import { inject, ref } from 'vue';
import { SAVE_BAR_TARGET } from 'dashboard/composables/usePageSave';
import Button from 'dashboard/components-next/button/Button.vue';
import UnsavedChangesGuard from 'dashboard/components-next/UnsavedChangesGuard.vue';

defineProps({
  hasChanges: { type: Boolean, default: false },
  disabled: { type: Boolean, default: false },
  saving: { type: Boolean, default: false },
  error: { type: String, default: '' },
  failedSections: { type: String, default: '' },
  allowNavigation: { type: Function, default: () => false },
});

defineEmits(['save', 'discard']);

const guard = ref(null);
const saveBarTarget = inject(SAVE_BAR_TARGET, null);
defineExpose({ requestLeave: () => guard.value.requestLeave() });
</script>

<template>
  <UnsavedChangesGuard
    ref="guard"
    :has-unsaved-changes="hasChanges"
    :allow-navigation="allowNavigation"
    @discard="$emit('discard')"
  />
  <Teleport :to="saveBarTarget || 'body'" :disabled="!saveBarTarget">
    <div
      v-if="hasChanges"
      class="pointer-events-none sticky bottom-0 z-30 mt-auto flex max-w-full shrink-0 justify-center pt-4 pb-[calc(env(safe-area-inset-bottom)+5rem)] md:pb-4"
    >
      <div
        data-save-bar
        class="pointer-events-auto flex w-fit max-w-full flex-col gap-2 rounded-xl border border-n-weak bg-n-solid-2 p-3 shadow-lg motion-reduce:[&_.animate-spin]:animate-none"
        :aria-label="$t('GENERAL.SAVE_STATE.UNSAVED')"
        :aria-busy="saving"
        role="region"
      >
        <div class="flex flex-wrap items-center justify-between gap-3">
          <p class="m-0 text-sm text-n-slate-12" role="status">
            {{
              saving
                ? $t('GENERAL.SAVE_STATE.SAVING')
                : $t('GENERAL.SAVE_STATE.UNSAVED')
            }}
          </p>
          <div class="ms-auto flex shrink-0 items-center gap-2">
            <Button
              intent="secondary"
              :label="$t('GENERAL.DISCARD')"
              :disabled="saving"
              @click="$emit('discard')"
            />
            <Button
              intent="primary"
              :label="$t('GENERAL.SAVE_STATE.SAVE')"
              :is-loading="saving"
              :disabled="saving || disabled"
              @click="$emit('save')"
            />
          </div>
        </div>
        <p
          v-if="error || failedSections"
          role="alert"
          class="m-0 max-w-lg text-sm text-n-ruby-11"
        >
          {{
            error ||
            $t('GENERAL.SAVE_STATE.FAILED', { sections: failedSections })
          }}
        </p>
      </div>
    </div>
  </Teleport>
</template>
