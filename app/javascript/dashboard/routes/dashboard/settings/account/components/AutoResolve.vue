<script setup>
import { h, ref, watch, computed } from 'vue';
import { useMapGetter } from 'dashboard/composables/store';
import { useI18n } from 'vue-i18n';
import { useAccount } from 'dashboard/composables/useAccount';
import { useAlert } from 'dashboard/composables';
import WithLabel from 'v3/components/Form/WithLabel.vue';
import Editor from 'next/Editor/Editor.vue';
import Checkbox from 'next/checkbox/Checkbox.vue';
import DurationInput from 'next/input/DurationInput.vue';
import SingleSelect from 'dashboard/components-next/filter/inputs/SingleSelect.vue';
import { DURATION_UNITS } from 'dashboard/components-next/input/constants';

const { t } = useI18n();
const MIN_AUTO_RESOLVE_MINUTES = 10;
const MAX_AUTO_RESOLVE_MINUTES = 999 * 24 * 60;
const duration = ref(0);
const unit = ref(DURATION_UNITS.MINUTES);
const message = ref('');
const labelToApply = ref({});
const ignoreWaiting = ref(false);
const isEnabled = ref(false);
const isSubmitting = ref(false);

const { currentAccount, updateAccount } = useAccount();

const labels = useMapGetter('labels/getLabels');

const saveError = ref('');
const initialSnapshot = ref('');
const labelOptions = computed(() =>
  labels.value?.length
    ? labels.value.map(label => ({
        id: label.title,
        name: label.title,
        icon: h('span', {
          class: `size-[12px] ring-1 ring-n-alpha-1 dark:ring-white/20 ring-inset rounded-sm`,
          style: { backgroundColor: label.color },
        }),
      }))
    : []
);

const selectedLabelName = computed(() => labelToApply.value?.name ?? null);
const snapshot = () =>
  JSON.stringify({
    enabled: isEnabled.value,
    duration: duration.value,
    message: message.value,
    ignoreWaiting: ignoreWaiting.value,
    label: selectedLabelName.value,
  });
const hasChanges = computed(
  () => initialSnapshot.value !== '' && snapshot() !== initialSnapshot.value
);
watch(snapshot, () => {
  saveError.value = '';
});
const reset = () => {
  const settings = currentAccount.value?.settings || {};
  duration.value = settings.auto_resolve_after ?? null;
  message.value = settings.auto_resolve_message ?? '';
  ignoreWaiting.value = settings.auto_resolve_ignore_waiting ?? false;
  labelToApply.value = settings.auto_resolve_label
    ? { id: settings.auto_resolve_label, name: settings.auto_resolve_label }
    : null;
  isEnabled.value = Boolean(duration.value);
  unit.value = DURATION_UNITS.MINUTES;
  if (duration.value && duration.value % (24 * 60) === 0) {
    unit.value = DURATION_UNITS.DAYS;
  } else if (duration.value && duration.value % 60 === 0) {
    unit.value = DURATION_UNITS.HOURS;
  }
  initialSnapshot.value = snapshot();
  saveError.value = '';
};
watch(() => currentAccount.value?.id, reset, { immediate: true });
const handleSubmit = async () => {
  if (isSubmitting.value || !hasChanges.value) return;
  if (
    isEnabled.value &&
    (!duration.value ||
      duration.value < MIN_AUTO_RESOLVE_MINUTES ||
      duration.value > MAX_AUTO_RESOLVE_MINUTES)
  ) {
    saveError.value = t('GENERAL_SETTINGS.FORM.AUTO_RESOLVE.DURATION.ERROR');
    return;
  }
  const settings = {
    auto_resolve_after: isEnabled.value ? duration.value : null,
    auto_resolve_message: isEnabled.value ? message.value : '',
    auto_resolve_ignore_waiting: isEnabled.value ? ignoreWaiting.value : false,
    auto_resolve_label: isEnabled.value ? selectedLabelName.value : null,
  };
  saveError.value = '';
  isSubmitting.value = true;
  try {
    await updateAccount(settings, { silent: true });
    reset();
    useAlert(t('GENERAL_SETTINGS.FORM.AUTO_RESOLVE.DURATION.API.SUCCESS'));
  } catch {
    saveError.value = t(
      'GENERAL_SETTINGS.FORM.AUTO_RESOLVE.DURATION.API.ERROR'
    );
  } finally {
    isSubmitting.value = false;
  }
};
defineExpose({
  hasChanges,
  saving: isSubmitting,
  error: saveError,
  save: handleSubmit,
  reset,
});
</script>

<template>
  <div
    class="flex flex-col w-full outline-1 outline outline-n-container rounded-xl bg-n-solid-2 divide-y divide-n-weak"
  >
    <div class="flex flex-col gap-2 items-start p-3.5">
      <div class="flex justify-between items-center w-full">
        <h3 class="text-heading-2 text-n-slate-12">
          {{ t('GENERAL_SETTINGS.FORM.AUTO_RESOLVE.TITLE') }}
        </h3>
        <div class="flex justify-end">
          <Checkbox
            v-model="isEnabled"
            :disabled="isSubmitting"
            :aria-label="t('GENERAL_SETTINGS.FORM.AUTO_RESOLVE.TITLE')"
          />
        </div>
      </div>
      <p class="mb-0 text-body-para text-n-slate-11">
        {{ t('GENERAL_SETTINGS.FORM.AUTO_RESOLVE.NOTE') }}
      </p>
    </div>

    <div v-if="isEnabled" class="p-3.5">
      <fieldset :disabled="isSubmitting" :inert="isSubmitting" class="min-w-0">
        <form
          class="grid min-w-0 grid-cols-1 gap-3"
          @submit.prevent="handleSubmit"
        >
          <WithLabel
            name="auto-resolve-duration"
            class="!space-y-1.5"
            :label="t('GENERAL_SETTINGS.FORM.AUTO_RESOLVE.DURATION.LABEL')"
            :help-message="
              t('GENERAL_SETTINGS.FORM.AUTO_RESOLVE.DURATION.HELP')
            "
          >
            <div class="grid w-full grid-cols-[minmax(0,1fr)_6rem] gap-2">
              <!-- allow 10 mins to 999 days -->
              <DurationInput
                id="auto-resolve-duration"
                v-model="duration"
                v-model:unit="unit"
                :disabled="isSubmitting"
                custom-unit-select
                custom-input-class="!px-3"
                :min="0"
                :max="MAX_AUTO_RESOLVE_MINUTES"
                class="w-full"
              />
            </div>
          </WithLabel>
          <WithLabel
            name="auto-resolve-message"
            class="!space-y-1.5"
            :label="t('GENERAL_SETTINGS.FORM.AUTO_RESOLVE.MESSAGE.LABEL')"
            :help-message="t('GENERAL_SETTINGS.FORM.AUTO_RESOLVE.MESSAGE.HELP')"
          >
            <Editor
              v-model="message"
              class="w-full"
              channel-type="Context::NoToolbar"
              enable-variables
              :enable-canned-responses="false"
              :show-character-count="false"
              :placeholder="
                t('GENERAL_SETTINGS.FORM.AUTO_RESOLVE.MESSAGE.PLACEHOLDER')
              "
            />
          </WithLabel>
          <WithLabel
            name="auto-resolve-preferences"
            class="!space-y-1.5"
            :label="t('GENERAL_SETTINGS.FORM.AUTO_RESOLVE.PREFERENCES')"
          >
            <div
              class="rounded-xl border border-n-weak bg-n-solid-1 w-full text-sm text-n-slate-12 divide-y divide-n-weak"
            >
              <div class="flex min-h-12 items-center justify-between gap-3 p-3">
                <span class="min-w-0">
                  {{
                    t('GENERAL_SETTINGS.FORM.AUTO_RESOLVE.IGNORE_WAITING.LABEL')
                  }}
                </span>
                <Checkbox
                  v-model="ignoreWaiting"
                  class="shrink-0"
                  :aria-label="
                    t('GENERAL_SETTINGS.FORM.AUTO_RESOLVE.IGNORE_WAITING.LABEL')
                  "
                />
              </div>
              <div
                class="flex min-h-12 flex-col items-start gap-1.5 p-3 sm:flex-row sm:items-center sm:justify-between sm:gap-3"
              >
                <span>
                  {{ t('GENERAL_SETTINGS.FORM.AUTO_RESOLVE.LABEL.LABEL') }}
                </span>
                <SingleSelect
                  v-model="labelToApply"
                  compact
                  class="w-full min-w-0 sm:max-w-52"
                  :options="labelOptions"
                  :placeholder="
                    $t('GENERAL_SETTINGS.FORM.AUTO_RESOLVE.LABEL.PLACEHOLDER')
                  "
                />
              </div>
            </div>
          </WithLabel>
        </form>
      </fieldset>
    </div>
  </div>
</template>
