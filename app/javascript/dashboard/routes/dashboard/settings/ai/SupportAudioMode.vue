<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAccount } from 'dashboard/composables/useAccount';
import { useAlert } from 'dashboard/composables';
import SelectMenu from 'dashboard/components-next/selectmenu/SelectMenu.vue';

const { t } = useI18n();
const { currentAccount, updateAccount } = useAccount();
const PREFIX = 'GENERAL_SETTINGS.FORM.AUDIO_TRANSCRIPTION.MODES';
const MODES = ['off', 'button', 'automatic'];

// Shows the choice at once while it is being saved.
const savingMode = ref('');
const mode = computed(
  () =>
    savingMode.value ||
    currentAccount.value?.settings?.audio_transcription_mode ||
    'button'
);
const options = computed(() =>
  MODES.map(value => ({
    value,
    label: t(`${PREFIX}.${value.toUpperCase()}.LABEL`),
  }))
);
const label = computed(() => t(`${PREFIX}.${mode.value.toUpperCase()}.LABEL`));

const select = async value => {
  if (savingMode.value || value === mode.value) return;
  savingMode.value = value;
  try {
    await updateAccount({ audio_transcription_mode: value });
    useAlert(t('GENERAL_SETTINGS.FORM.AUDIO_TRANSCRIPTION.API.SUCCESS'));
  } catch {
    useAlert(t('GENERAL_SETTINGS.FORM.AUDIO_TRANSCRIPTION.API.ERROR'));
  } finally {
    savingMode.value = '';
  }
};
</script>

<template>
  <SelectMenu
    :model-value="mode"
    :options="options"
    :label="label"
    sub-menu-position="bottom"
    :aria-label="t('SUPPORT_TASKS.AUDIO_LABEL')"
    @update:model-value="select"
  />
</template>
