<script setup>
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAccount } from 'dashboard/composables/useAccount';
import { useAlert } from 'dashboard/composables';
import Input from 'dashboard/components-next/input/Input.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Switch from 'dashboard/components-next/switch/Switch.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import SectionLayout from './SectionLayout.vue';

const { t } = useI18n();
const { currentAccount, updateAccount } = useAccount();
const form = ref(null);
const isSubmitting = ref(false);
const days = computed(() => [
  { value: 1, label: t('PROACTIVE_ALERTS.DAYS.1') },
  { value: 2, label: t('PROACTIVE_ALERTS.DAYS.2') },
  { value: 3, label: t('PROACTIVE_ALERTS.DAYS.3') },
  { value: 4, label: t('PROACTIVE_ALERTS.DAYS.4') },
  { value: 5, label: t('PROACTIVE_ALERTS.DAYS.5') },
  { value: 6, label: t('PROACTIVE_ALERTS.DAYS.6') },
  { value: 0, label: t('PROACTIVE_ALERTS.DAYS.0') },
]);
const fields = computed(() => [
  {
    key: 'whatsapp_window_minutes',
    label: t('PROACTIVE_ALERTS.FIELDS.whatsapp_window_minutes'),
    min: 15,
    max: 240,
    unit: t('PROACTIVE_ALERTS.UNITS.MINUTES'),
  },
  {
    key: 'unanswered_hours',
    label: t('PROACTIVE_ALERTS.FIELDS.unanswered_hours'),
    min: 1,
    max: 48,
    unit: t('PROACTIVE_ALERTS.UNITS.HOURS'),
  },
]);
const hourFields = ['start_hour', 'end_hour'];
const hourOptions = first =>
  Array.from({ length: 24 }, (_, index) => ({
    value: first + index,
    label: `${String(first + index).padStart(2, '0')}:00`,
  }));
const startHours = hourOptions(0);
const endHours = hourOptions(1);
const timezone = computed(() =>
  currentAccount.value.reporting_timezone.split('/').pop().replace(/_/g, ' ')
);

watch(
  () => currentAccount.value?.settings?.proactive_alerts,
  settings => {
    if (settings) {
      form.value = { ...settings, working_days: [...settings.working_days] };
    }
  },
  { immediate: true, deep: true }
);

const save = async () => {
  isSubmitting.value = true;
  try {
    const settings = form.value.enabled ? form.value : { enabled: false };
    await updateAccount({ proactive_alerts: settings }, { silent: true });
    useAlert(t('PROACTIVE_ALERTS.SAVED'));
  } catch {
    useAlert(t('PROACTIVE_ALERTS.ERROR'));
  } finally {
    isSubmitting.value = false;
  }
};
</script>

<template>
  <SectionLayout
    :title="t('PROACTIVE_ALERTS.TITLE')"
    :description="t('PROACTIVE_ALERTS.DESCRIPTION')"
    with-border
  >
    <form v-if="form" class="grid gap-4" @submit.prevent="save">
      <label class="flex items-center gap-3 text-body-main">
        <Switch
          v-model="form.enabled"
          :disabled="isSubmitting"
          :aria-label="t('PROACTIVE_ALERTS.ENABLED')"
        />
        {{ t('PROACTIVE_ALERTS.ENABLED') }}
      </label>
      <p class="text-sm text-n-slate-11">
        {{
          t('PROACTIVE_ALERTS.SCHEDULE_NOTE', {
            timezone,
          })
        }}
      </p>
      <fieldset
        class="grid min-w-0 gap-4"
        :disabled="!form.enabled || isSubmitting"
      >
        <div class="grid grid-cols-1 gap-4 sm:grid-cols-2">
          <div
            v-for="field in fields"
            :key="field.key"
            class="grid content-start gap-2"
          >
            <label
              :for="`proactive-alerts-${field.key}`"
              class="text-heading-3 text-n-slate-12"
            >
              {{ field.label }}
            </label>
            <div class="flex items-center gap-2">
              <Input
                :id="`proactive-alerts-${field.key}`"
                class="flex-1"
                :model-value="form[field.key]"
                type="number"
                :min="String(field.min)"
                :max="String(field.max)"
                :aria-describedby="`proactive-alerts-${field.key}-unit`"
                required
                step="1"
                @update:model-value="form[field.key] = Number($event)"
              />
              <span
                :id="`proactive-alerts-${field.key}-unit`"
                class="w-16 text-sm text-n-slate-11"
                >{{ field.unit }}</span
              >
            </div>
          </div>
          <fieldset
            v-for="key in hourFields"
            :key="key"
            class="grid min-w-0 content-start gap-2"
          >
            <legend class="mb-2 text-heading-3 text-n-slate-12">
              {{ t(`PROACTIVE_ALERTS.FIELDS.${key}`) }}
            </legend>
            <Select
              v-model="form[key]"
              :options="key === 'start_hour' ? startHours : endHours"
              :aria-label="t(`PROACTIVE_ALERTS.FIELDS.${key}`)"
              full-width
            />
          </fieldset>
        </div>
        <fieldset class="min-w-0">
          <legend class="mb-2 text-body-main">
            {{ t('PROACTIVE_ALERTS.WORKING_DAYS') }}
          </legend>
          <div class="flex flex-wrap gap-x-4 gap-y-2">
            <label
              v-for="day in days"
              :key="day.value"
              class="flex min-h-11 items-center gap-2"
            >
              <input
                v-model="form.working_days"
                type="checkbox"
                :value="day.value"
              />
              {{ day.label }}
            </label>
          </div>
        </fieldset>
        <label class="flex items-center gap-3 text-body-main">
          <Switch
            v-model="form.escalate"
            :aria-label="t('PROACTIVE_ALERTS.ESCALATE')"
          />
          {{ t('PROACTIVE_ALERTS.ESCALATE') }}
        </label>
      </fieldset>
      <p class="text-sm text-n-slate-11">
        {{ t('PROACTIVE_ALERTS.PREFERENCES') }}
      </p>
      <div>
        <Button
          intent="primary"
          type="submit"
          :is-loading="isSubmitting"
          :disabled="isSubmitting"
          :label="t('PROACTIVE_ALERTS.SAVE')"
        />
      </div>
    </form>
  </SectionLayout>
</template>
