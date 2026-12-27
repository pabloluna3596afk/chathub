<script setup>
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import RadioCard from 'dashboard/components-next/radioCard/RadioCard.vue';
import { MODE, activationChoices, defaultChoice } from './labelSuggestions';

const props = defineProps({
  panel: { type: Object, required: true },
  saving: { type: Boolean, default: false },
});
const emit = defineEmits(['confirm']);

const { t, locale } = useI18n();
const dialogRef = ref(null);

const choices = computed(() => activationChoices(props.panel));
const choice = ref(defaultChoice(props.panel, choices.value));
const active = computed(
  () => !!props.panel.mode && props.panel.mode !== MODE.OFF
);

const readyDescription = computed(() => {
  const { readyTitles, readyDisabled } = choices.value;
  if (readyDisabled) return t('LABEL_SUGGESTIONS.DIALOG.READY_NONE');
  const names = new Intl.ListFormat(locale.value, {
    style: 'long',
    type: 'conjunction',
  }).format(readyTitles);
  return t(
    'LABEL_SUGGESTIONS.DIALOG.READY_DESC',
    { count: readyTitles.length, names },
    readyTitles.length
  );
});
const allDescription = computed(() =>
  choices.value.wrongTenths === null
    ? t('LABEL_SUGGESTIONS.DIALOG.ALL_UNKNOWN')
    : t('LABEL_SUGGESTIONS.DIALOG.ALL_DESC', {
        count: choices.value.wrongTenths,
      })
);

const open = () => {
  choice.value = defaultChoice(props.panel, choices.value);
  dialogRef.value?.open();
};
const close = () => dialogRef.value?.close();

watch(
  () => props.panel.mode,
  () => {
    if (!dialogRef.value) return;
    choice.value = defaultChoice(props.panel, choices.value);
  }
);

defineExpose({ open, close });
</script>

<template>
  <Dialog
    ref="dialogRef"
    :title="
      active
        ? t('LABEL_SUGGESTIONS.DIALOG.TITLE_CHANGE')
        : t('LABEL_SUGGESTIONS.DIALOG.TITLE')
    "
    :description="t('LABEL_SUGGESTIONS.DIALOG.DESC')"
    :confirm-button-label="
      active
        ? t('LABEL_SUGGESTIONS.DIALOG.SAVE')
        : t('LABEL_SUGGESTIONS.ACTIVATE')
    "
    :cancel-button-label="t('LABEL_SUGGESTIONS.DIALOG.CANCEL')"
    :is-loading="saving"
    width="md"
    body-scroll
    @confirm="emit('confirm', choice)"
  >
    <div class="flex flex-col gap-3" role="radiogroup">
      <RadioCard
        id="label-suggestions-ready"
        name="label-suggestions-mode"
        :label="t('LABEL_SUGGESTIONS.DIALOG.READY_LABEL')"
        :description="readyDescription"
        :is-active="choice === MODE.READY"
        :disabled="choices.readyDisabled"
        :disabled-label="t('LABEL_SUGGESTIONS.DIALOG.NOT_YET')"
        :disabled-message="t('LABEL_SUGGESTIONS.DIALOG.READY_NONE')"
        @select="choice = MODE.READY"
      />
      <RadioCard
        id="label-suggestions-all"
        name="label-suggestions-mode"
        :label="t('LABEL_SUGGESTIONS.DIALOG.ALL_LABEL')"
        :description="allDescription"
        :is-active="choice === MODE.ALL"
        @select="choice = MODE.ALL"
      />
    </div>
  </Dialog>
</template>
