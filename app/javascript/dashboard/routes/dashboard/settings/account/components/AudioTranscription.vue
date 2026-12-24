<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAccount } from 'dashboard/composables/useAccount';
import { useAlert } from 'dashboard/composables';
import SectionLayout from './SectionLayout.vue';
import RadioCard from 'dashboard/components-next/radioCard/RadioCard.vue';
import BagIcon from 'next/plans/BagIcon.vue';

const { t } = useI18n();
const { currentAccount, updateAccount } = useAccount();

// Shows the choice at once while it is being saved.
const savingMode = ref('');
const selectedMode = computed(
  () =>
    savingMode.value || currentAccount.value?.settings?.audio_transcription_mode
);
const modes = computed(() => [
  {
    id: 'off',
    label: t('GENERAL_SETTINGS.FORM.AUDIO_TRANSCRIPTION.MODES.OFF.LABEL'),
    description: t(
      'GENERAL_SETTINGS.FORM.AUDIO_TRANSCRIPTION.MODES.OFF.DESCRIPTION'
    ),
  },
  {
    id: 'button',
    label: t('GENERAL_SETTINGS.FORM.AUDIO_TRANSCRIPTION.MODES.BUTTON.LABEL'),
    description: t(
      'GENERAL_SETTINGS.FORM.AUDIO_TRANSCRIPTION.MODES.BUTTON.DESCRIPTION'
    ),
  },
  {
    id: 'automatic',
    label: t('GENERAL_SETTINGS.FORM.AUDIO_TRANSCRIPTION.MODES.AUTOMATIC.LABEL'),
    description: t(
      'GENERAL_SETTINGS.FORM.AUDIO_TRANSCRIPTION.MODES.AUTOMATIC.DESCRIPTION'
    ),
  },
]);

const selectMode = async mode => {
  if (savingMode.value) return;
  savingMode.value = mode;
  try {
    await updateAccount({ audio_transcription_mode: mode });
    useAlert(t('GENERAL_SETTINGS.FORM.AUDIO_TRANSCRIPTION.API.SUCCESS'));
  } catch {
    useAlert(t('GENERAL_SETTINGS.FORM.AUDIO_TRANSCRIPTION.API.ERROR'));
  } finally {
    savingMode.value = '';
  }
};
</script>

<template>
  <SectionLayout
    :title="t('GENERAL_SETTINGS.FORM.AUDIO_TRANSCRIPTION.TITLE')"
    description=""
    with-border
  >
    <template #description>
      <span class="flex items-start gap-1.5">
        <BagIcon bag="internal" class="mt-1 size-3.5 shrink-0" />
        {{ t('GENERAL_SETTINGS.FORM.AUDIO_TRANSCRIPTION.NOTE') }}
      </span>
    </template>
    <fieldset
      class="flex min-w-0 flex-col gap-3"
      :aria-label="t('GENERAL_SETTINGS.FORM.AUDIO_TRANSCRIPTION.TITLE')"
    >
      <RadioCard
        v-for="mode in modes"
        :id="mode.id"
        :key="mode.id"
        name="audio-transcription-mode"
        :label="mode.label"
        :description="mode.description"
        :is-active="selectedMode === mode.id"
        @select="selectMode"
      />
    </fieldset>
    <p class="mt-3 text-body-main text-n-slate-11">
      {{ t('GENERAL_SETTINGS.FORM.AUDIO_TRANSCRIPTION.CAPTAIN_NOTE') }}
    </p>
  </SectionLayout>
</template>
