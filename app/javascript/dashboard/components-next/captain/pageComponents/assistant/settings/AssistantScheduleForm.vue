<script setup>
import { useAssistantName } from 'dashboard/composables/useAssistantName';
import { ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import SaveBar from 'dashboard/components-next/SaveBar.vue';
import { useFormSave } from 'dashboard/composables/useFormSave';
import RadioCard from 'dashboard/components-next/radioCard/RadioCard.vue';

const props = defineProps({
  persist: { type: Function, default: null },
  assistant: {
    type: Object,
    default: () => ({}),
  },
});

const emit = defineEmits(['submit']);

const { t } = useI18n();
const { nameRichFrom } = useAssistantName(() => props.assistant);

const RESPONSE_WINDOW = {
  ALWAYS: 'always',
  BUSINESS_HOURS: 'business_hours',
  OUTSIDE_BUSINESS_HOURS: 'outside_business_hours',
};

const OPTIONS = Object.values(RESPONSE_WINDOW);

const selected = ref(RESPONSE_WINDOW.ALWAYS);

const handleSubmit = () => {
  const payload = {
    config: { ...props.assistant.config, response_window: selected.value },
  };
  if (props.persist) return props.persist(payload);
  emit('submit', payload);
  return false;
};

const formSave = useFormSave({
  read: () => selected.value,
  restore: saved => {
    selected.value = saved;
  },
  persist: handleSubmit,
  errorMessage: () => t('CAPTAIN.ASSISTANTS.EDIT.ERROR_MESSAGE'),
  label: () => t('CAPTAIN.ASSISTANTS.SETTINGS.SCHEDULE.TITLE'),
});

watch(
  () => props.assistant,
  newAssistant => {
    if (newAssistant && !formSave.hasChanges.value) {
      selected.value =
        newAssistant.config?.response_window || RESPONSE_WINDOW.ALWAYS;
      formSave.accept();
    }
  },
  { immediate: true }
);
</script>

<template>
  <div class="flex flex-col gap-4">
    <div class="flex flex-col gap-3">
      <RadioCard
        v-for="option in OPTIONS"
        :id="option"
        :key="option"
        :label="
          t(`CAPTAIN.ASSISTANTS.FORM.SCHEDULE.${option.toUpperCase()}.LABEL`)
        "
        :description="
          nameRichFrom(
            t(`CAPTAIN.ASSISTANTS.FORM.SCHEDULE.${option.toUpperCase()}.DESC`)
          )
        "
        :is-active="selected === option"
        @select="selected = $event"
      />
    </div>
    <p class="text-sm text-n-slate-11">
      {{ t('CAPTAIN.ASSISTANTS.FORM.SCHEDULE.HINT') }}
    </p>
    <SaveBar
      v-if="!formSave.managed"
      :has-changes="formSave.hasChanges.value"
      :saving="formSave.saving.value"
      :error="formSave.error.value"
      @save="formSave.save"
      @discard="formSave.discard"
    />
  </div>
</template>
