<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';

const props = defineProps({
  stage: { type: Object, default: null },
  stages: { type: Array, default: () => [] },
  isLoading: { type: Boolean, default: false },
  error: { type: String, default: '' },
});
const emit = defineEmits(['delete', 'select']);
const { t } = useI18n();
const dialog = ref(null);
const targetId = ref('');
const choices = computed(() =>
  props.stages
    .filter(
      stage => stage.id !== props.stage?.id && stage.kind === props.stage?.kind
    )
    .map(stage => ({ value: Number(stage.id), label: stage.name }))
);
const needsTarget = computed(
  () => Number(props.stage?.opportunitiesCount || 0) > 0
);
const open = stage => {
  emit('select', stage);
  targetId.value = '';
  dialog.value?.open();
};
const confirm = () => {
  if (needsTarget.value && !targetId.value) return;
  emit('delete', needsTarget.value ? Number(targetId.value) : null);
};
defineExpose({ open, close: () => dialog.value?.close() });
</script>

<template>
  <Dialog
    ref="dialog"
    compact
    type="alert"
    :title="
      t('SALES_PIPELINE.SETTINGS.STAGE_DELETE.TITLE', { name: stage?.name })
    "
    :description="
      needsTarget
        ? t('SALES_PIPELINE.SETTINGS.STAGE_DELETE.MOVE', {
            count: stage?.opportunitiesCount,
          })
        : t('SALES_PIPELINE.SETTINGS.STAGE_DELETE.EMPTY')
    "
    :confirm-button-label="t('SALES_PIPELINE.SETTINGS.DELETE')"
    :disable-confirm-button="needsTarget && !targetId"
    :is-loading="isLoading"
    @confirm="confirm"
  >
    <div class="flex flex-col gap-2">
      <ComboBox
        v-if="needsTarget"
        v-model="targetId"
        chat-menu
        :options="choices"
        :label="t('SALES_PIPELINE.SETTINGS.STAGE_DELETE.DESTINATION')"
      />
      <p v-if="error" role="alert" class="text-sm text-n-ruby-11">
        {{ error }}
      </p>
    </div>
  </Dialog>
</template>
