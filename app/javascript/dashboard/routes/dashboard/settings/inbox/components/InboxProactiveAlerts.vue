<script setup>
import { computed, useId } from 'vue';
import { useI18n } from 'vue-i18n';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import SettingsToggleSection from 'dashboard/components-next/Settings/SettingsToggleSection.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import { isWhatsappAlertInbox } from '../helpers/proactiveAlerts';

const props = defineProps({
  inbox: { type: Object, required: true },
  workingHoursEnabled: { type: Boolean, required: true },
  timezone: { type: String, required: true },
  disabled: { type: Boolean, default: false },
});
// Checkboxes, not switches: nothing here applies until the page is saved.
const settings = defineModel({ type: Object, required: true });
const { t } = useI18n();
const fieldId = useId();
const update = (key, value) => {
  settings.value = { ...settings.value, [key]: value };
};
const isWhatsapp = computed(() => isWhatsappAlertInbox(props.inbox));
const timezoneLabel = computed(() =>
  props.timezone.split('/').pop().replace(/_/g, ' ')
);
const waitOptions = computed(() =>
  [30, 60, 120, 240].map(minutes => ({
    value: minutes,
    label:
      minutes === 30
        ? t('PROACTIVE_ALERTS.MINUTES', { count: minutes })
        : t(
            minutes === 60 ? 'PROACTIVE_ALERTS.HOUR' : 'PROACTIVE_ALERTS.HOURS',
            {
              count: minutes / 60,
            }
          ),
  }))
);
const windowOptions = computed(() =>
  [60, 120, 240].map(minutes => ({
    value: minutes,
    label: t(
      minutes === 60
        ? 'PROACTIVE_ALERTS.HOUR_BEFORE'
        : 'PROACTIVE_ALERTS.HOURS_BEFORE',
      { count: minutes / 60 }
    ),
  }))
);
const scheduleText = computed(() => {
  if (!settings.value.enabled) return t('PROACTIVE_ALERTS.DESCRIPTION');
  return props.workingHoursEnabled
    ? t('PROACTIVE_ALERTS.SCHEDULE', { timezone: timezoneLabel.value })
    : t('PROACTIVE_ALERTS.ANYTIME');
});
const timeFields = computed(() => [
  {
    key: 'unanswered_minutes',
    icon: 'i-lucide-message-circle',
    label: t('PROACTIVE_ALERTS.WAIT'),
    options: waitOptions.value,
  },
  ...(isWhatsapp.value
    ? [
        {
          key: 'whatsapp_window_minutes',
          icon: 'i-lucide-hourglass',
          label: t('PROACTIVE_ALERTS.WINDOW'),
          options: windowOptions.value,
        },
      ]
    : []),
]);
</script>

<template>
  <SettingsToggleSection
    :header="t('PROACTIVE_ALERTS.TITLE')"
    :description="scheduleText"
    hide-toggle
  >
    <template #header>
      <label :for="`${fieldId}-enabled`">
        {{ t('PROACTIVE_ALERTS.TITLE') }}
      </label>
    </template>
    <template #hiddenToggle>
      <Checkbox
        :id="`${fieldId}-enabled`"
        class="shrink-0"
        :disabled="disabled"
        :model-value="settings.enabled"
        @update:model-value="update('enabled', $event)"
      />
    </template>
    <div
      v-if="settings.enabled"
      class="flex w-full flex-col gap-4 px-4 pt-3 text-body-main text-n-slate-12"
    >
      <div
        v-for="field in timeFields"
        :key="field.key"
        class="flex flex-col gap-2 sm:flex-row sm:items-center sm:justify-between sm:gap-4"
      >
        <span class="flex min-w-0 items-center gap-2">
          <Icon :icon="field.icon" class="size-3.5 shrink-0 text-n-slate-11" />
          {{ field.label }}
        </span>
        <!-- ComboBox always fills its parent, so the width goes here. -->
        <div class="w-36 max-w-full shrink-0">
          <ComboBox
            :disabled="disabled"
            :model-value="settings[field.key]"
            :options="field.options"
            :aria-label="field.label"
            chat-menu
            :show-search="false"
            :allow-deselect="false"
            @update:model-value="update(field.key, $event)"
          />
        </div>
      </div>
      <div class="flex items-center justify-between gap-4">
        <label
          :for="`${fieldId}-escalate`"
          class="flex min-w-0 items-center gap-2"
        >
          <Icon
            icon="i-lucide-user-round"
            class="size-3.5 shrink-0 text-n-slate-11"
          />
          {{ t('PROACTIVE_ALERTS.ESCALATE') }}
        </label>
        <Checkbox
          :id="`${fieldId}-escalate`"
          class="shrink-0"
          :disabled="disabled"
          :model-value="settings.escalate"
          @update:model-value="update('escalate', $event)"
        />
      </div>
      <p v-if="workingHoursEnabled" class="m-0 text-n-slate-11">
        {{ t('PROACTIVE_ALERTS.DEFERRED') }}
      </p>
    </div>
  </SettingsToggleSection>
</template>
